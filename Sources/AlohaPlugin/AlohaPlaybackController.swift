import AVFoundation
import Combine
import Foundation
import MediaPlayer
import SwiftUI
import GnoixPluginKit

struct AlohaTrack: Identifiable, Equatable {
    let id: UUID
    var title: String
    var artist: String
    var album: String
    var streamURL: URL?
    var headers: [String: String]
    var sourceTrack: MusicTrack?
    var sourceCredit: String?

    init(title: String, artist: String = "Unknown Artist", album: String = "", streamURL: URL? = nil,
         headers: [String: String] = [:], sourceTrack: MusicTrack? = nil, sourceCredit: String? = nil) {
        self.id = UUID()
        self.title = title
        self.artist = artist
        self.album = album
        self.streamURL = streamURL
        self.headers = headers
        self.sourceTrack = sourceTrack
        self.sourceCredit = sourceCredit
    }
}

@MainActor
final class AlohaPlaybackController: ObservableObject {
    static let shared = AlohaPlaybackController()

    @Published private(set) var currentTrack: AlohaTrack?
    @Published private(set) var queue: [AlohaTrack] = []
    @Published private(set) var isPlaying = false
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var duration: Double = 0
    @Published var selectedSkin: AlohaPlayerSkin = .standard
    @Published var searchText = ""
    @Published var streamURLText = ""
    @Published var presentsFullPlayer = false
    @Published var errorMessage: String?
    @Published private(set) var resolvingTrackID: String?
    @Published private(set) var currentLyrics: MusicLyrics?
    @Published private(set) var lyricsLoading = false

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var lyricsTask: Task<Void, Never>?
    private weak var preferences: GnoixPreferencesProviding?

    var onTrackChange: (() -> Void)?

    private init() {
        configureAudioSession()
        configureRemoteCommands()
    }

    func configure(context: GnoixModuleContext) {
        preferences = context.preferences
        selectedSkin = AlohaPlayerSkin(
            rawValue: context.preferences.string(forKey: "playerSkin") ?? ""
        ) ?? .standard
    }

    func choose(_ skin: AlohaPlayerSkin) {
        selectedSkin = skin
        preferences?.set(skin.rawValue, forKey: "playerSkin")
    }

    func addStream(_ urlString: String, title: String) {
        guard let url = URL(string: urlString),
              ["https", "http", "file"].contains(url.scheme?.lowercased() ?? "") else {
            errorMessage = "请输入有效的音频 URL"
            return
        }
        let track = AlohaTrack(
            title: title.isEmpty ? url.deletingPathExtension().lastPathComponent : title,
            streamURL: url
        )
        queue.append(track)
        refreshRemoteCommandAvailability()
        if currentTrack == nil { play(track) }
    }

    func playCatalogTrack(_ sourceTrack: MusicTrack) {
        guard resolvingTrackID == nil else { return }
        resolvingTrackID = sourceTrack.id
        Task {
            defer { resolvingTrackID = nil }
            do {
                let stream = try await AlohaMusicSourceResolver.shared.resolve(sourceTrack)
                let track = AlohaTrack(
                    title: sourceTrack.title,
                    artist: sourceTrack.artistLine,
                    album: sourceTrack.album ?? "",
                    streamURL: stream.url,
                    headers: stream.headers,
                    sourceTrack: sourceTrack,
                    sourceCredit: stream.upstream
                )
                queue.append(track)
                refreshRemoteCommandAvailability()
                play(track)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func play(_ track: AlohaTrack) {
        guard let url = track.streamURL else {
            errorMessage = "该曲目尚无可播放地址"
            return
        }

        player?.pause()
        removePlayerObservers()
        currentTrack = track
        loadLyrics(for: track.sourceTrack, trackID: track.id)
        elapsed = 0
        duration = 0
        configureAudioSession()

        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": track.headers])
        let item = AVPlayerItem(asset: asset)
        let nextPlayer = AVPlayer(playerItem: item)
        player = nextPlayer
        observePlayer(nextPlayer, item: item)
        nextPlayer.play()
        isPlaying = true
        updateNowPlaying()
        refreshRemoteCommandAvailability()
        onTrackChange?()
    }

    private func loadLyrics(for sourceTrack: MusicTrack?, trackID: UUID) {
        lyricsTask?.cancel()
        currentLyrics = nil
        guard let sourceTrack else {
            lyricsLoading = false
            return
        }
        lyricsLoading = true
        lyricsTask = Task { [weak self] in
            let result = await AlohaMusicLyricsLoader().lyrics(for: sourceTrack)
            guard let self, !Task.isCancelled, self.currentTrack?.id == trackID else { return }
            self.currentLyrics = result
            self.lyricsLoading = false
        }
    }

    func togglePlayback() {
        guard let player else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            configureAudioSession()
            player.play()
            isPlaying = true
        }
        updateNowPlaying()
    }

    func seek(to value: Double) {
        guard let player else { return }
        let target = max(0, min(value, duration > 0 ? duration : value))
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in self?.updateNowPlaying() }
        }
    }

    func skipNext() {
        guard let track = currentTrack,
              let index = queue.firstIndex(where: { $0.id == track.id }),
              queue.indices.contains(index + 1) else { return }
        play(queue[index + 1])
    }

    func skipPrevious() {
        guard currentTrack != nil else { return }
        if elapsed > 3 {
            seek(to: 0)
            return
        }
        guard let track = currentTrack,
              let index = queue.firstIndex(where: { $0.id == track.id }),
              index > 0 else {
            seek(to: 0)
            return
        }
        play(queue[index - 1])
    }

    private func configureAudioSession() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playback,
                mode: .default,
                options: [.allowAirPlay, .allowBluetoothA2DP]
            )
            try session.setActive(true)
        } catch {
            errorMessage = error.localizedDescription
        }
        #endif
    }

    private func configureRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()

        commands.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlaybackIfNeeded(playing: true) }
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlaybackIfNeeded(playing: false) }
            return .success
        }
        commands.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skipNext() }
            return .success
        }
        commands.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skipPrevious() }
            return .success
        }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: event.positionTime) }
            return .success
        }

        commands.playCommand.isEnabled = true
        commands.pauseCommand.isEnabled = true
        commands.changePlaybackPositionCommand.isEnabled = true
        refreshRemoteCommandAvailability()
    }

    private func togglePlaybackIfNeeded(playing: Bool) {
        guard let player, isPlaying != playing else { return }
        if playing {
            configureAudioSession()
            player.play()
        } else {
            player.pause()
        }
        isPlaying = playing
        updateNowPlaying()
    }

    private func observePlayer(_ observedPlayer: AVPlayer, item: AVPlayerItem) {
        timeObserver = observedPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self, weak observedPlayer] time in
            Task { @MainActor in
                guard let self, let observedPlayer else { return }
                let seconds = time.seconds
                self.elapsed = seconds.isFinite && seconds >= 0 ? seconds : 0
                let itemDuration = observedPlayer.currentItem?.duration.seconds ?? 0
                self.duration = itemDuration.isFinite && itemDuration > 0 ? itemDuration : 0
                self.updateNowPlaying()
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.skipNext() }
        }
    }

    private func removePlayerObservers() {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = nil

        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
    }

    private func refreshRemoteCommandAvailability() {
        let hasTrack = currentTrack != nil
        let hasNext = currentTrack.flatMap { track in
            queue.firstIndex(where: { $0.id == track.id })
        }.map { queue.indices.contains($0 + 1) } ?? false

        let commands = MPRemoteCommandCenter.shared()
        commands.nextTrackCommand.isEnabled = hasNext
        commands.previousTrackCommand.isEnabled = hasTrack
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        let index = queue.firstIndex(where: { $0.id == track.id })
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: index ?? 0,
            MPNowPlayingInfoPropertyPlaybackQueueCount: queue.count
        ]
    }
}

enum AlohaPlayerSkin: String, CaseIterable, Identifiable {
    case standard, glass, studio, turntable
    var id: String { rawValue }
    var title: String {
        switch self {
        case .standard: "Standard"
        case .glass: "Glass"
        case .studio: "Studio"
        case .turntable: "Turntable"
        }
    }
}

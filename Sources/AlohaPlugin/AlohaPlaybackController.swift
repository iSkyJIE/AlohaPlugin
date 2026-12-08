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
    var artworkURL: URL?
    var streamURL: URL?

    init(title: String, artist: String = "Unknown Artist", album: String = "", artworkURL: URL? = nil, streamURL: URL? = nil) {
        self.id = UUID()
        self.title = title
        self.artist = artist
        self.album = album
        self.artworkURL = artworkURL
        self.streamURL = streamURL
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
    @Published var presentsFullPlayer = false
    @Published var searchText = ""
    @Published var streamURLText = ""
    @Published var errorMessage: String?

    private var player: AVPlayer?
    private var timeObserver: Any?
    private weak var contextStorage: GnoixStorageProviding?
    var onTrackChange: (() -> Void)?

    private init() {
        selectedSkin = AlohaPlayerSkin(rawValue: UserDefaults.standard.string(forKey: "aloha.music.playerSkin") ?? "") ?? .standard
        configureAudioSession()
        configureRemoteCommands()
    }

    func configure(context: GnoixModuleContext) {
        contextStorage = context.storage
    }

    func choose(_ skin: AlohaPlayerSkin) {
        selectedSkin = skin
        UserDefaults.standard.set(skin.rawValue, forKey: "aloha.music.playerSkin")
    }

    func addStream(_ urlString: String, title: String) {
        guard let url = URL(string: urlString), ["https", "http", "file"].contains(url.scheme?.lowercased() ?? "") else {
            errorMessage = "请输入有效的音频 URL"
            return
        }
        let track = AlohaTrack(title: title.isEmpty ? url.deletingPathExtension().lastPathComponent : title, streamURL: url)
        queue.append(track)
        if currentTrack == nil { play(track) }
    }

    func play(_ track: AlohaTrack) {
        guard let url = track.streamURL else {
            errorMessage = "该曲目尚无可播放地址"
            return
        }
        player?.pause()
        if let timeObserver, let player { player.removeTimeObserver(timeObserver) }
        currentTrack = track
        player = AVPlayer(url: url)
        player?.play()
        isPlaying = true
        observePlayer()
        updateNowPlaying()
        onTrackChange?()
    }

    func togglePlayback() {
        guard let player else { return }
        if isPlaying { player.pause() } else { player.play() }
        isPlaying.toggle()
        updateNowPlaying()
    }

    func seek(to value: Double) {
        let target = CMTime(seconds: max(0, value), preferredTimescale: 600)
        player?.seek(to: target)
    }

    func skipNext() {
        guard let track = currentTrack,
              let index = queue.firstIndex(where: { $0.id == track.id }),
              queue.indices.contains(index + 1) else { return }
        play(queue[index + 1])
    }

    func skipPrevious() {
        guard let track = currentTrack,
              let index = queue.firstIndex(where: { $0.id == track.id }),
              index > 0 else { return }
        play(queue[index - 1])
    }

    private func configureAudioSession() {
        #if os(iOS)
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetoothA2DP])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            errorMessage = error.localizedDescription
        }
        #endif
    }

    private func configureRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player?.play(); self?.isPlaying = true }
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.player?.pause(); self?.isPlaying = false }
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
    }

    private func observePlayer() {
        guard let player else { return }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                self.elapsed = time.seconds.isFinite ? time.seconds : 0
                let seconds = player.currentItem?.duration.seconds ?? 0
                self.duration = seconds.isFinite ? seconds : 0
            }
        }
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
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

import SwiftUI
import SceneKit
import UIKit

struct AlohaMusicHomeView: View {
    @EnvironmentObject private var playback: AlohaPlaybackController
    @State private var title = ""
    @State private var showPlayer = false
    @State private var catalogSearch = MusicSearchModel()
    @State private var catalogQuery = ""
    @State private var catalogKind: MusicSearchKind = .songs

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerSection
                    catalogSection
                    queueSection
                    skinSection
                }
                .padding()
            }
            .navigationTitle("Aloha Music")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showPlayer = true } label: { Image(systemName: "waveform") }
                        .disabled(playback.currentTrack == nil)
                }
            }
            .sheet(isPresented: $showPlayer) { AlohaPlayerScreen().environmentObject(playback) }
        }
        .alert("播放提示", isPresented: Binding(
            get: { playback.errorMessage != nil },
            set: { if !$0 { playback.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { playback.errorMessage = nil }
        } message: { Text(playback.errorMessage ?? "") }
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("ALOHA").font(.caption.bold()).tracking(3).foregroundStyle(.secondary)
                Text("Music for every moment").font(.largeTitle.bold())
            }
            Spacer()
            Image(systemName: "waveform").font(.system(size: 34, weight: .light))
        }
    }

    private var catalogSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("在线音乐").font(.title2.bold())
            Text("选择歌曲即可按订阅音源的频道顺序解析并播放。")
                .font(.subheadline).foregroundStyle(.secondary)
            searchControls
            searchStatus
            searchResults
            manualStreamControls
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
    }

    private var searchControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("搜索歌曲、歌手、专辑或歌单", text: $catalogQuery)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.search)
                .onChange(of: catalogQuery) { _, value in
                    catalogSearch.search(value, kind: catalogKind)
                }
            Picker("搜索类型", selection: $catalogKind) {
                Text("歌曲").tag(MusicSearchKind.songs)
                Text("专辑").tag(MusicSearchKind.albums)
                Text("歌单").tag(MusicSearchKind.playlists)
                Text("综合").tag(MusicSearchKind.top)
            }
            .pickerStyle(.segmented)
            .onChange(of: catalogKind) { _, kind in
                catalogSearch.search(catalogQuery, kind: kind, immediately: true)
            }
        }
    }

    @ViewBuilder
    private var searchStatus: some View {
        if catalogSearch.busy {
            ProgressView("正在搜索曲库…")
        }
        if !catalogSearch.failures.isEmpty {
            let sourceNames = catalogSearch.failures.keys.map { $0.name }.joined(separator: "、")
            Text("部分音乐源暂时无法响应：\(sourceNames)")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        if !catalogSearch.results.isEmpty {
            VStack(spacing: 10) {
                ForEach(catalogSearch.results, id: \.id) { (track: MusicTrack) in
                    Button {
                        playback.playCatalogTrack(track)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "music.note").frame(width: 34, height: 34)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                Text(track.artistLine).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            if playback.resolvingTrackID == track.id {
                                ProgressView().controlSize(.small)
                            } else {
                                Text(MusicPlatform.allCases.first { track.id.hasPrefix($0.rawValue + ":") }?.name ?? "Music")
                                    .font(.caption2).foregroundStyle(.tertiary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(playback.resolvingTrackID != nil)
                }
            }
        }
        if !catalogSearch.collections.isEmpty {
            VStack(spacing: 10) {
                ForEach(catalogSearch.collections, id: \.id) { (collection: MusicCollection) in
                    HStack {
                        Image(systemName: collection.kind == .album ? "square.stack" : "music.note.list")
                        VStack(alignment: .leading) {
                            Text(collection.title).font(.subheadline)
                            Text(collection.subtitle ?? collection.platform.name).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(collection.trackCount.map(String.init) ?? "")
                            .font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private var manualStreamControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("手动音频地址测试").font(.subheadline.bold())
            TextField("歌曲名称", text: $title).textFieldStyle(.roundedBorder)
            TextField("音频 URL（https://…）", text: $playback.streamURLText)
                .textFieldStyle(.roundedBorder).textInputAutocapitalization(.never).keyboardType(.URL)
            Button {
                playback.addStream(playback.streamURLText, title: title)
                playback.streamURLText = ""
                title = ""
            } label: {
                Label("添加并播放", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    private var queueSection: some View {
        if !playback.queue.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("播放队列").font(.title2.bold())
                ForEach(playback.queue) { track in
                    Button {
                        playback.play(track)
                        showPlayer = true
                    } label: {
                        HStack {
                            Image(systemName: "music.note").frame(width: 42, height: 42)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading) {
                                Text(track.title).foregroundStyle(.primary)
                                Text(track.artist).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if playback.currentTrack?.id == track.id { Image(systemName: "waveform") }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var skinSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("播放器主题").font(.title2.bold())
            ForEach(AlohaPlayerSkin.allCases) { skin in
                Button { playback.choose(skin) } label: {
                    HStack {
                        Text(skin.title)
                        Spacer()
                        if playback.selectedSkin == skin { Image(systemName: "checkmark.circle.fill") }
                    }
                    .padding(14)
                    .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct AlohaMiniPlayerView: View {
    @EnvironmentObject private var playback: AlohaPlaybackController
    var body: some View {
        if let track = playback.currentTrack {
            HStack(spacing: 12) {
                Image(systemName: "music.note").frame(width: 38, height: 38)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading) {
                    Text(track.title).font(.subheadline.bold()).lineLimit(1)
                    Text(track.artist).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { playback.presentsFullPlayer = true } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                Button { playback.skipPrevious() } label: { Image(systemName: "backward.end.fill") }
                Button { playback.togglePlayback() } label: { Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill") }
                Button { playback.skipNext() } label: { Image(systemName: "forward.end.fill") }
            }.padding(12).background(.regularMaterial, in: Capsule())
        }
    }
}

struct AlohaFullPlayerPresenter: View {
    @EnvironmentObject private var playback: AlohaPlaybackController
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .sheet(isPresented: $playback.presentsFullPlayer) {
                AlohaPlayerScreen().environmentObject(playback)
            }
    }
}

struct AlohaPlayerScreen: View {
    @EnvironmentObject private var playback: AlohaPlaybackController
    @Environment(\.dismiss) private var dismiss
    @State private var showsLyrics = false
    var body: some View {
        Group {
            switch playback.selectedSkin {
            case .standard: StandardPlayerSkin()
            case .glass: GlassPlayerSkin()
            case .studio: StudioPlayerSkin()
            case .turntable: TurntablePlayerSkin()
            }
        }
        .environmentObject(playback)
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline).padding(12).background(.ultraThinMaterial, in: Circle())
            }.padding()
        }
        .overlay(alignment: .topLeading) {
            Button { showsLyrics = true } label: {
                Image(systemName: "text.quote").font(.headline).padding(12).background(.ultraThinMaterial, in: Circle())
            }.padding()
        }
        .sheet(isPresented: $showsLyrics) {
            AlohaLyricsSheet().environmentObject(playback)
        }
    }
}

private struct StandardPlayerSkin: View {
    @EnvironmentObject private var playback: AlohaPlaybackController
    var body: some View {
        ZStack {
            LinearGradient(colors: [.black, .indigo.opacity(0.55), .black], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            VStack(spacing: 28) {
                Spacer()
                albumArt(size: 270)
                trackInfo(playback, light: true)
                progress(playback, light: true)
                transport(playback, light: true)
                Spacer()
            }.padding(28).foregroundStyle(.white)
        }
    }
}

private struct GlassPlayerSkin: View {
    @EnvironmentObject private var playback: AlohaPlaybackController
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: [.purple, .black, .blue.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
                VStack(spacing: 0) {
                    Spacer()
                    albumArt(size: min(proxy.size.width - 72, 300))
                    VStack(spacing: 20) {
                        trackInfo(playback, light: true)
                        progress(playback, light: true)
                        transport(playback, light: true)
                    }
                    .padding(26)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 34))
                    .overlay(RoundedRectangle(cornerRadius: 34).stroke(.white.opacity(0.24), lineWidth: 1))
                    .padding(.top, 30)
                    Spacer()
                }.padding(24)
            }
        }
    }
}

private struct StudioPlayerSkin: View {
    @EnvironmentObject private var playback: AlohaPlaybackController
    var body: some View {
        ZStack {
            Color(red: 0.94, green: 0.93, blue: 0.90).ignoresSafeArea()
            VStack(spacing: 22) {
                HStack { Text("STUDIO").font(.caption.bold()).tracking(4); Spacer(); Image(systemName: "slider.horizontal.3") }
                Spacer()
                ZStack {
                    Circle().stroke(.black.opacity(0.12), lineWidth: 12)
                    Circle().trim(from: 0, to: playback.duration > 0 ? playback.elapsed / playback.duration : 0)
                        .stroke(Color.red, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                    albumArt(size: 220).clipShape(Circle())
                }.frame(width: 270, height: 270)
                trackInfo(playback, light: false)
                progress(playback, light: false)
                transport(playback, light: false)
                HStack { Label("SHUFFLE", systemImage: "shuffle"); Spacer(); Label("REPEAT", systemImage: "repeat") }
                    .font(.caption.bold()).padding().background(.white, in: RoundedRectangle(cornerRadius: 14))
                Spacer()
            }.padding(28).foregroundStyle(.black)
        }
    }
}

private struct TurntablePlayerSkin: View {
    @EnvironmentObject private var playback: AlohaPlaybackController

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color(white: 0.035).ignoresSafeArea()
                VStack(spacing: 14) {
                    HStack {
                        Text("ALOHA RECORDS").font(.caption.bold()).tracking(3)
                        Spacer()
                        Text("33⅓ RPM · SCENEKIT").font(.caption.monospaced())
                    }
                    .foregroundStyle(.white.opacity(0.7))

                    AlohaTurntableSceneView(
                        queue: playback.queue,
                        currentTrackID: playback.currentTrack?.id,
                        isPlaying: playback.isPlaying,
                        progress: playback.duration > 0 ? playback.elapsed / playback.duration : 0
                    )
                    .frame(height: min(max(proxy.size.height * 0.52, 300), 460))
                    .clipShape(RoundedRectangle(cornerRadius: 24))

                    trackInfo(playback, light: true)
                    progress(playback, light: true)
                    transport(playback, light: true)
                    Spacer(minLength: 0)
                }
                .padding(22)
                .foregroundStyle(.white)
            }
        }
    }
}

/// The upstream GLB model and animation stage, rendered by SceneKit inside the plugin.
private struct AlohaTurntableSceneView: UIViewRepresentable {
    let queue: [AlohaTrack]
    let currentTrackID: UUID?
    let isPlaying: Bool
    let progress: Double

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.backgroundColor = UIColor.clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 30
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        view.isPlaying = true
        context.coordinator.attach(to: view)
        context.coordinator.update(view, queue: queue, currentTrackID: currentTrackID, isPlaying: isPlaying, progress: progress)
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.update(view, queue: queue, currentTrackID: currentTrackID, isPlaying: isPlaying, progress: progress)
    }

    @MainActor
    final class Coordinator: NSObject {
        private var stage: TurntableStage?

        func attach(to view: SCNView) {
            guard stage == nil,
                  let url = Bundle(for: AlohaPluginEntry.self).url(forResource: "turntable", withExtension: "glb"),
                  let data = try? Data(contentsOf: url),
                  let model = try? GLBModel(data: data) else { return }

            let stage = TurntableStage(model: model, light: true)
            self.stage = stage
            view.scene = stage.scene
            view.pointOfView = stage.cameraNode
            view.delegate = stage
            stage.onPace = { [weak view] pace in
                view?.isPlaying = pace != .still
            }
            view.isPlaying = true
        }

        func update(_ view: SCNView, queue: [AlohaTrack], currentTrackID: UUID?, isPlaying: Bool, progress: Double) {
            guard let stage else { return }
            var inputs = stage.inputs
            inputs.records = queue.map {
                TurntableRecord(id: $0.id.uuidString, title: $0.title, artist: $0.artist)
            }
            inputs.current = queue.firstIndex(where: { $0.id == currentTrackID })
            inputs.playing = isPlaying
            inputs.progress = max(0, min(1, progress))
            inputs.browsing = true
            inputs.aspect = Double(max(view.bounds.width, 1)) / Double(max(view.bounds.height, 1))
            inputs.height = Double(view.bounds.height)
            inputs.top = 0.05
            inputs.bottom = 0.08
            stage.inputs = inputs
        }

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let stage, let view = gesture.view else { return }
            let delta = gesture.translation(in: view)
            if gesture.state == .changed {
                if abs(delta.x) > abs(delta.y) {
                    stage.drag(by: Double(-delta.x) / 160)
                } else {
                    stage.orbit(yaw: Double(delta.x) * 0.12, pitch: Double(-delta.y) * 0.12)
                }
                gesture.setTranslation(.zero, in: view)
            } else if gesture.state == .ended || gesture.state == .cancelled {
                stage.endDrag(velocity: Double(-gesture.velocity(in: view).x) / 160)
            }
        }
    }
}

private func albumArt(size: CGFloat) -> some View {
    RoundedRectangle(cornerRadius: 24)
        .fill(LinearGradient(colors: [.indigo, .purple, .pink], startPoint: .topLeading, endPoint: .bottomTrailing))
        .overlay(Image(systemName: "music.note").font(.system(size: size * 0.28, weight: .ultraLight)).foregroundStyle(.white.opacity(0.85)))
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.25), radius: 22, y: 12)
}

@MainActor
private func trackInfo(_ playback: AlohaPlaybackController, light: Bool) -> some View {
    VStack(spacing: 6) {
        Text(playback.currentTrack?.title ?? "Not Playing").font(.title2.bold()).lineLimit(1)
        Text(playback.currentTrack?.artist ?? "AlohaPlugin")
            .foregroundStyle(light ? Color.white.opacity(0.7) : Color.secondary)
        if let credit = playback.currentTrack?.sourceCredit, credit.hasPrefix("音源：") {
            Text(credit).font(.caption2).foregroundStyle(light ? Color.white.opacity(0.55) : Color.secondary)
        }
    }.multilineTextAlignment(.center)
}

@MainActor
private func progress(_ playback: AlohaPlaybackController, light: Bool) -> some View {
    VStack {
        Slider(value: Binding(get: {
            playback.duration > 0 ? min(playback.elapsed, playback.duration) : 0
        }, set: { playback.seek(to: $0) }), in: 0...max(1, playback.duration))
        HStack {
            Text(time(playback.elapsed))
            Spacer()
            Text(time(playback.duration))
        }.font(.caption.monospacedDigit()).foregroundStyle(light ? Color.white.opacity(0.65) : Color.secondary)
    }
}

@MainActor
private func transport(_ playback: AlohaPlaybackController, light: Bool) -> some View {
    HStack(spacing: 42) {
        Button { playback.skipPrevious() } label: { Image(systemName: "backward.end.fill").font(.title2) }
        Button { playback.togglePlayback() } label: {
            Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 28, weight: .bold)).frame(width: 74, height: 74)
                .background(light ? Color.white : Color.black, in: Circle())
                .foregroundStyle(light ? Color.black : Color.white)
        }
        Button { playback.skipNext() } label: { Image(systemName: "forward.end.fill").font(.title2) }
    }.buttonStyle(.plain).foregroundStyle(light ? Color.white : Color.black)
}

private func time(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "0:00" }
    return String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
}

private struct AlohaLyricsSheet: View {
    @EnvironmentObject private var playback: AlohaPlaybackController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let lyrics = playback.currentLyrics {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 22) {
                                ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(line.text.isEmpty ? "♪" : line.text)
                                            .font(.title3.weight(lyrics.index(at: playback.elapsed) == index ? .bold : .medium))
                                            .foregroundStyle(lyrics.index(at: playback.elapsed) == index ? .primary : .secondary)
                                        if let translation = line.translation, !translation.isEmpty {
                                            Text(translation).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(index)
                                }
                            }
                            .padding(24)
                        }
                        .onChange(of: lyrics.index(at: playback.elapsed)) { _, index in
                            guard let index else { return }
                            withAnimation(.easeInOut(duration: 0.25)) {
                                proxy.scrollTo(index, anchor: .center)
                            }
                        }
                    }
                } else if playback.lyricsLoading {
                    ProgressView("正在获取歌词…")
                } else {
                    ContentUnavailableView("暂无歌词", systemImage: "text.quote", description: Text("该曲目暂时没有可用的在线歌词"))
                }
            }
            .navigationTitle("歌词")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

struct AlohaMusicSettingsView: View {
    @EnvironmentObject private var playback: AlohaPlaybackController
    @State private var musicQuality = UserDefaults.standard.string(forKey: "musicQuality") ?? "losslessPreferred"
    @State private var hywKey = (UserDefaults.standard.dictionary(forKey: "musicProviderKeys") as? [String: String])?["hyw"] ?? ""

    var body: some View {
        Form {
            Section("播放器样式") {
                Picker("主题", selection: $playback.selectedSkin) {
                    ForEach(AlohaPlayerSkin.allCases) { skin in Text(skin.title).tag(skin) }
                }
                .onChange(of: playback.selectedSkin) { _, skin in playback.choose(skin) }
            }
            Section("音源与音质") {
                Picker("音质偏好", selection: $musicQuality) {
                    Text("无损优先").tag("losslessPreferred")
                    Text("仅无损").tag("losslessOnly")
                    Text("高音质").tag("high")
                    Text("标准音质").tag("standard")
                }
                .onChange(of: musicQuality) { _, value in
                    UserDefaults.standard.set(value, forKey: "musicQuality")
                }
                SecureField("HYW 密钥（可选）", text: $hywKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: hywKey) { _, value in
                        var keys = UserDefaults.standard.dictionary(forKey: "musicProviderKeys") as? [String: String] ?? [:]
                        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty { keys.removeValue(forKey: "hyw") }
                        else { keys["hyw"] = trimmed }
                        UserDefaults.standard.set(keys, forKey: "musicProviderKeys")
                    }
                Text("默认音源：bright-harbor.pages.dev。GD Music 每 5 分钟最多 50 次请求；星海仅作备用频道并按配置注明来源。未填写 HYW 密钥时会自动跳过该频道。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("关于") {
                LabeledContent("插件", value: "AlohaPlugin")
                LabeledContent("播放引擎", value: "AVPlayer")
                LabeledContent("解析引擎", value: "JavaScriptCore")
                LabeledContent("版本", value: "0.1.0")
            }
        }
    }
}
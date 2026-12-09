import Combine
import Foundation
import SwiftUI
import GnoixPluginKit

@objc(AlohaPluginEntry)
@MainActor
public final class AlohaPluginEntry: NSObject, GnoixPluginEntryPoint {
    public static func register() {
        let module = AlohaMusicModule.shared
        ModuleRegistry.shared.register(
            RegisteredModule(
                descriptor: AlohaMusicModule.descriptor,
                capabilities: AlohaMusicModule.capabilities,
                makeModule: { module }
            )
        )
        // Installing/enabling the plugin must also clear any stale disabled-module flag.
        // The host loader currently verifies registration through sortedModules, which omits disabled IDs.
        ModuleRegistry.shared.enable(id: AlohaMusicModule.descriptor.id)
        ModuleRegistry.shared.nowPlaying = module
    }
}

@MainActor
public final class AlohaMusicModule: GnoixModule, GnoixNowPlayingProviding {
    public static let shared = AlohaMusicModule()
    public static let descriptor = GnoixModuleDescriptor(
        id: "aloha.music",
        title: "音乐",
        iconSystemName: "music.note",
        order: 40,
        version: "0.1.0"
    )
    public static let capabilities: Set<GnoixCapability> = [.backgroundAudio]

    private let playback = AlohaPlaybackController.shared
    private let trackChanges = PassthroughSubject<Bool, Never>()

    private init() {
        playback.onTrackChange = { [weak self] in self?.trackChanges.send(true) }
    }

    public func makeRootView(context: GnoixModuleContext) -> AnyView {
        playback.configure(context: context)
        return AnyView(AlohaMusicHomeView().environmentObject(playback))
    }

    public func makeSettingsView(context: GnoixModuleContext) -> AnyView? {
        AnyView(AlohaMusicSettingsView().environmentObject(playback))
    }

    public func moduleDidActivate() {}
    public func moduleDidDeactivate() {}
    public func moduleWillUnload() {}

    public var hasTrack: Bool { playback.currentTrack != nil }
    public var trackChangedPublisher: AnyPublisher<Bool, Never> {
        trackChanges.eraseToAnyPublisher()
    }
    public func makeMiniPlayerView() -> AnyView {
        AnyView(AlohaMiniPlayerView().environmentObject(playback))
    }
    public func makeFullPlayerPresenter() -> AnyView {
        AnyView(AlohaFullPlayerPresenter().environmentObject(playback))
    }
}

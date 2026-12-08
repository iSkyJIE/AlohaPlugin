# Music porting plan

## Confirmed Gnoix integration points
Audited in `iSkyJIE/Gnoix`:
- `PluginKit/Plugin/GnoixPluginEntryPoint.swift`: Objective-C discoverable plugin entry point.
- `PluginKit/Plugin/GnoixPluginManifest.swift`: plugin manifest contract.
- `Gnoix/PluginHost/ModulePluginLoader.swift`: scans external plugins under `Documents/Plugins`, checks API compatibility, loads the plugin binary and invokes its entry class.
- `PluginKit/Contract/GnoixModule.swift`: `GnoixModule`, descriptor, capabilities and lifecycle.
- `PluginKit/Contract/ModuleRegistry.swift`: registration, lazy module instances and `nowPlaying`.
- `PluginKit/Contract/GnoixModuleContext.swift`: injected preferences, theme, storage, network and logging.
- `PluginKit/Contract/GnoixHostRouting.swift`: host routing and `GnoixNowPlayingProviding` mini/full player surface.
- `PluginKit/Contract/GnoixPlayerSurfaceProviding.swift`: host web-player surface contract.

The plugin must target the exact PluginKit API version and Swift ABI/build environment used by the host. Do not import Gnoix app implementation types or change the host as part of this port.

## Upstream source inventory
Audited in `jo32/tvbox-silicon`:
- `App/MusicPlayerSkins.swift`: Standard, Glass, Studio and Turntable identifiers, persistence and access rules.
- `App/MusicNowPlayingScreen.swift`: iOS Now Playing composition and selection between the distinct skins.
- `App/MusicPlayerViews.swift`: compact player, controls, progress, status and lyric preview.
- `App/MusicStudioSkin.swift`: Studio player.
- `App/Turntable/MusicTurntableSkin.swift`: 3D turntable, record sleeves, gestures and queue presentation.
- `App/MusicPlaybackSession.swift`: AVFoundation session, queue lifecycle, track state, lyrics, seeking, repeat and shuffle.
- `Sources/TVCore/MusicModels.swift` and `MusicProviders.swift`: core music models and stream provider abstraction.

Other music-domain files identified include `MusicBrowse.swift`, `MusicCatalog.swift`, `MusicCloudChannels.swift`, `MusicCollectionCatalogs.swift`, `MusicCollections.swift`, `MusicDownloads.swift`, `MusicLyrics.swift`, `MusicLXSources.swift`, `MusicMiguKuwo.swift`, `MusicNeteaseCollections.swift`, `MusicNetwork.swift`, `MusicOnlineTTML.swift`, `MusicPlaylists.swift`, `MusicQueue.swift`, `MusicResolution.swift`, `MusicSearchModel.swift`, `MusicSourceHealth.swift`, and `MusicTimedLyrics.swift`.

The upstream `TVCore` Swift package is not a standalone music library: its dependency graph also includes media, script-runtime, archive and binary framework dependencies. Audit the complete transitive dependency graph before importing code; do not blindly pull the entire package into the plugin.

## Plugin architecture
1. Export a stable `@objc` entry class conforming to `GnoixPluginEntryPoint`.
2. Register a `GnoixModule` with stable ID `aloha.music`.
3. Request `backgroundAudio` through `GnoixCapability`.
4. Keep playback, queue, lyrics, provider and skin state inside the plugin.
5. Implement `GnoixNowPlayingProviding` for the mini-player and full-player presenter. The host must not depend on concrete plugin view types.
6. Use injected module context for preferences, data/cache directories, theme, network and logging.
7. Package the plugin binary and private dependencies into a `.gnoixplugin` folder with a matching `manifest.json`. Verify exact loader binary discovery and dependency loading rules before publishing an archive.

## Phases
- [x] Confirm destination repository and create development branch.
- [x] Audit Gnoix plugin contracts and upstream music source inventory.
- [ ] Audit all transitive dependencies of the four player compositions.
- [ ] Establish the plugin framework build target against the exact Gnoix PluginKit contract.
- [ ] Port music models, catalog/provider adapters, and playback domain logic.
- [ ] Port Standard, Glass, Studio, and Turntable as four separate compositions.
- [ ] Port browsing, search, playlists, queue, lyrics, downloads, quality selection and settings.
- [ ] Implement background audio and lock-screen / Now Playing integration.
- [ ] Build and verify the installable `.gnoixplugin` package, signing and private framework loading.
- [ ] Run automated and device tests on iPhone and expanded/foldable layouts.

## Acceptance checklist
- All four skins are selectable, distinct, and preserve their own layout, animations and gestures.
- Skin choice persists across launches.
- Do not silently replace Glass or Studio with Standard because of upstream account/Pro gating; expose all four unless the product owner explicitly chooses otherwise.
- Playback controls, queue, seeking, synced lyrics and track changes work in every skin.
- Catalog browsing, search, provider resolution and audio playback work end to end.
- Background audio and lock-screen controls reflect actual plugin playback state.
- Install, disable, update and removal work through Gnoix's plugin flow.
- iPhone portrait, landscape and expanded/foldable layouts keep controls usable and Turntable gestures stable.
- No development changes are made to Gnoix `main`.

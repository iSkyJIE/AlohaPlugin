# Pinned upstream music sources

Source repository: https://github.com/jo32/tvbox-silicon
Pinned commit: `ab364b60a1eedafb7d8002178d541f01ec83d8ec`
Commit URL: https://github.com/jo32/tvbox-silicon/commit/ab364b60a1eedafb7d8002178d541f01ec83d8ec

The `Upstream/tvbox-silicon` directory contains source snapshots copied from this exact revision. They are retained as the reference implementation for the port and are not all part of the current Xcode target yet.

## Player UI and session
- `App/MusicPlayerSkins.swift`
- `App/MusicNowPlayingScreen.swift`
- `App/MusicStudioSkin.swift`
- `App/Turntable/MusicTurntableSkin.swift`
- `App/MusicPlaybackSession.swift`
- `App/MusicPlayerViews.swift`
- `App/MusicArtworkBackdrop.swift`
- `App/MusicMiniPlayer.swift`
- `App/MusicPlaylistViews.swift`
- `App/MusicView.swift`
- `App/MusicOnlineLyricsSettings.swift`
- `App/MusicSongInfoView.swift`
- `App/MusicLyricsPicker.swift`
- `App/MusicWordLyrics.swift`
- Additional supporting UI and control files under `App/`.

## Music domain and providers
- `Sources/TVCore/MusicModels.swift`
- `MusicProviders.swift`, `MusicQueue.swift`, `MusicLyrics.swift`, `MusicTimedLyrics.swift`, `MusicMatching.swift`
- `MusicBrowse.swift`, `MusicCatalog.swift`, `MusicSearchModel.swift`, `MusicResolution.swift`
- `MusicNetwork.swift`, `MusicMiguKuwo.swift`, `MusicNeteaseCollections.swift`, `MusicPlaylists.swift`
- `MusicCollections.swift`, `MusicExtensions.swift`, `MusicDownloads.swift`, `MusicCloudChannels.swift`, `MusicLXSources.swift`, `MusicSourceHealth.swift`, `MusicOnlineTTML.swift`
- `MusicCollectionCatalogs.swift`, `MusicSearchFilter.swift`, `MusicSourceSong.swift`, `MusicVideos.swift`, `MusicLyricsChoice.swift`
- `Sources/TVCore/ScriptAssets/music/prelude.js`

The upstream TVCore package also depends on video/media engines, script runtimes, archive libraries and binary frameworks. The port must extract and build the music dependency closure, not blindly link the entire TVCore package.

## Adaptation status
These files are reference snapshots, not a completed drop-in port. App-level dependencies such as `Store`, `L10n`, account access, artwork palette services, TVCore shared utilities and resource bundles still need to be adapted to Gnoix's plugin boundary. Keep upstream notices intact and comply with the repository's GPL-3.0 license.

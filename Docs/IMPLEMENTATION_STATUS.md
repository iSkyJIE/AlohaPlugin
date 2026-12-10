# Implementation status

The standalone plugin shell has a Gnoix entry point, module registration, AVFoundation playback controller, background audio session setup, remote-command handlers, Now Playing metadata, mini-player/full-player surfaces, and four distinct prototype player compositions.

The prototype currently accepts a direct stream URL. It is not the finished upstream port and must not be distributed as a completed music player.

Pinned upstream UI and TVCore music source snapshots are stored under `Upstream/tvbox-silicon`. These are reference sources and are not yet compiled into the plugin. The full catalog/provider dependency closure, upstream player view/resource adaptation, original Turntable 3D model and art assets, synced lyrics, collection/playlist flows, and end-to-end device validation remain outstanding.


## YouTube-first music integration (in progress)

The music search model now registers an ordinary YouTube catalog before QQ, NetEase, Migu and Kuwo. The new catalog adapts standard YouTube WEB search video renderers into music tracks, parses public playlist search results, and follows continuation tokens when fetching playlist tracks. No YouTube Music-specific search endpoint or FEmusic payload is used.

The native YouTube playback path now requests the previously tested VISIONOS player profile (client name 101, version 1.02, visitorData) and accepts direct AAC audio/mp4 adaptive formats only, suitable for the iOS AVPlayer path. The music source resolver tries this YouTube path before loading the optional TVBox subscription; a merged track may fall back to its other catalog IDs if YouTube resolution fails.

**Not yet verified:** the GitHub Actions build is running; live YouTube search and audio resolution have not been exercised from the host; playlist UI pagination and full device playback/lock-screen behavior still require integration testing. The current collection protocol retains its existing `MusicCollections.trackLimit` cap, so this first implementation is not yet an unlimited/infinite playlist streaming interface.

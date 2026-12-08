# Implementation status

The standalone plugin shell has a Gnoix entry point, module registration, AVFoundation playback controller, background audio session setup, remote-command handlers, Now Playing metadata, mini-player/full-player surfaces, and four distinct prototype player compositions.

The prototype currently accepts a direct stream URL. It is not the finished upstream port and must not be distributed as a completed music player.

Pinned upstream UI and TVCore music source snapshots are stored under `Upstream/tvbox-silicon`. These are reference sources and are not yet compiled into the plugin. The full catalog/provider dependency closure, upstream player view/resource adaptation, original Turntable 3D model and art assets, synced lyrics, collection/playlist flows, and end-to-end device validation remain outstanding.

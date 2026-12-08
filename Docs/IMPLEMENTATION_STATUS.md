# Implementation status

This repository is being built in stages. The initial runtime scaffold now defines the Gnoix entry point, module registration, playback controller, AVFoundation audio-session setup, remote command hooks, mini-player surface and four separate SwiftUI skin compositions.

**This is not yet the complete upstream port.** The current scaffold supports direct stream URL playback for integration testing. Catalog search/providers, upstream queue and lyrics models, original visual assets/animations, and the exact upstream four-skin implementations remain to be ported and validated. Do not distribute this scaffold as a finished player.

The next source-port work must pin an upstream commit, audit each skin's complete transitive view/model/resource dependencies, then bring over the actual implementation with its notices and GPLv3 obligations intact.

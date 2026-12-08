# AlohaPlugin

An independent music plugin for [Gnoix](https://github.com/iSkyJIE/Gnoix), based on the music experience in [tvbox-silicon](https://github.com/jo32/tvbox-silicon).

## Goals
- Integrate as an external `.gnoixplugin`; keep music business logic outside the Gnoix host.
- Port music browsing, search, catalog, queue, playback, lyrics, and settings.
- Preserve all four distinct upstream Now Playing skins: **Standard**, **Glass**, **Studio**, and **Turntable**. These are separate compositions and interaction models, not a recoloring of one shared screen.
- Use Gnoix PluginKit contracts and host-provided services.
- Support iPhone portrait, landscape, and expanded/foldable layouts.

## Status
The repository and `feature/music-plugin-port` branch are initialized. Source audit is underway; the complete implementation and device validation are not yet complete.

See [Docs/PORTING.md](Docs/PORTING.md) for the source audit and acceptance checklist. See [UPSTREAM.md](UPSTREAM.md) for attribution and licensing.

# YouTube-first music source

## Product decision

Aloha Music is a dedicated music source and player. YouTube is its primary catalog and playback provider. It must not be implemented as a video-on-demand source with music labels, nor should QQ Music or NetEase Cloud Music become the default.

## Provider priority

1. **YouTube / YouTube Music (primary)** — search tracks, artists, albums, playlists and music mixes; browse recommendations; resolve playable audio streams; preserve playlist order and continuation.
2. **Supplementary catalogs** — QQ Music, NetEase Cloud Music, Migu and Kuwo may enrich metadata or act as optional fallback providers when a YouTube match or stream is unavailable. They must never silently displace a valid YouTube result.
3. **User-configured subscription resolvers** — keep the existing `tvbox-music.json` resolver as an optional route for supported platforms. It is not a replacement for native YouTube playback.

## Reuse from the YouTube VOD work

- Reuse the proven YouTube InnerTube request/session bootstrap and playback resolution behavior from the Aloha YouTube VOD plugin where compatible.
- Adapt the result model to music tracks and audio-only playback. Do not expose the VOD category browser or video detail-page interaction as the music UI.
- Keep playlist continuation support: do not truncate public playlists to the first 100 entries. Prefer cached metadata/pages and incremental loading so opening a large playlist does not synchronously fetch every page.
- Support YouTube Music-oriented discovery and metadata while retaining robust YouTube video search as a fallback for official audio, topic uploads, music videos and user playlists.
- Treat audio extraction as stream resolution, not as a claim that YouTube provides lossless audio. Display only verified stream properties.

## Music experience

The dedicated music UI owns recommendations, search, track/artist/album/playlist pages, queue, shuffle, repeat, lyrics, artwork, mini-player, full player, background audio and lock-screen controls. YouTube is the default provider and source label. Supplementary providers are clearly identified and user-selectable.

## Acceptance criteria

- A fresh install searches and plays YouTube music without requiring QQ/NetEase credentials or a third-party music subscription.
- YouTube results and playable YouTube audio are preferred when available.
- Public YouTube playlists retain their actual title and can load all entries through continuation without an arbitrary 100-track cap.
- Large playlists do not require a full multi-page download before the first screen can open.
- Shuffle is a real queue action, not a fake track or episode entry.
- Background playback, remote controls, queue progression and interruption handling work with YouTube-resolved audio.
- Supplementary catalogs and custom resolver channels remain optional fallbacks and do not change YouTube's primary status.
- The video-on-demand UI and its category navigation are not reused as the music browsing interface.

## Implementation note

The current music-port scaffold contains QQ/NetEase/Migu/Kuwo catalogs and a configurable `tvbox-music.json` resolver, but no first-class YouTube catalog is wired into `MusicSearchModel` yet. This is an implementation task, not an already completed capability. Device validation must be reported separately from static or fixture tests.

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
- Use ordinary YouTube search as the sole discovery source. Identify official audio, Topic uploads, music videos and user playlists from YouTube results; do not add a separate YouTube Music search path.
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

The first implementation is now present on `feature/music-source-20261210`: `YouTubeMusicCatalog` is registered first in `MusicSearchModel.defaultCatalogs`, ordinary YouTube WEB search results are adapted into `MusicTrack`, public playlist search results become `MusicCollection`, and playlist browsing follows YouTube continuation tokens up to the existing `MusicCollections.trackLimit`. Playback resolution attempts the YouTube VISIONOS player first and selects direct AAC `audio/mp4` adaptive formats only, then uses existing supplementary subscription routes only when a merged track has another catalog ID. This is code integration, not yet a claim of a successful build or device playback; report CI and physical-device validation separately.


## Integration boundary confirmed during code audit

The existing music core already provides the right extension point: `MusicCatalogSource` supplies paged track search, while `MusicCollectionSource` supplies album/playlist search and collection tracks. `MusicSearchModel` fans out across catalogs and merges by `MusicPlatform`; therefore YouTube must be represented as a first-class platform and its catalog must be registered first. The current default list is still QQ, NetEase, Migu and Kuwo, so the YouTube-first behavior is not implemented yet.

Keep discovery and playback as separate adapters:

- **YouTube catalog adapter:** use the ordinary YouTube InnerTube search/browse endpoints already exercised by the VOD plugin. Convert relevant video renderers into `MusicTrack` values and playlist renderers into `MusicCollection` values. Do not call YouTube Music-specific endpoints or use its FEmusic search payload. Filter/adapt ordinary YouTube results for music relevance; support official audio, Topic uploads, music videos and user playlists.
- **YouTube audio resolver:** accept the YouTube video ID stored on the track and return a short-lived `ResolvedMusicStream`. Reuse the already device-validated VOD playback request profile only for this player step; do not reuse the VOD category/search UI as the music catalog.
- **Session/bootstrap:** preserve the proven VOD homepage bootstrap fields (API key, client version and visitorData) and pass visitorData consistently. The validated player profile is VISIONOS client name 101, client version 1.02, with the tested playback context. This applies to player resolution, not to a separate YouTube Music discovery API. Treat this as a compatibility profile, not a permanent YouTube API guarantee.
- **Audio-only selection:** choose an audio-capable adaptive format (audio MIME type / codec, no video track) from `streamingData.adaptiveFormats`. Do not select a combined video+audio MP4 merely because it happens to contain AAC. Carry required request headers with the resolved stream, and never log signed URLs or query strings.
- **Playback quality:** YouTube streams are not to be labeled lossless. Report only codec/bitrate/sample-rate data actually verified by the existing music prober. The resolver's claimed quality is not evidence.
- **Playlists:** preserve the actual YouTube playlist ID and title. Keep continuation tokens per collection/page and load incrementally; do not reuse the VOD plugin's fake episode/random-play entry. Shuffle belongs to the music queue.
- **Priority:** YouTube must remain first in catalog ordering and playback candidates. Supplementary catalogs may enrich a YouTube track or offer an explicitly identified fallback, but must not merge a different recording into it solely because title and artist text match.

## Implementation sequence

1. Add YouTube as a first-class `MusicPlatform` and audit all exhaustive switches, raw-value persistence and custom subscription resolver mappings.
2. Implement and fixture-test ordinary YouTube InnerTube search/browse parsers independently of networking.
3. Add the YouTube catalog to the default catalog list and verify that YouTube-first ordering survives incremental search results and cross-catalog merging.
4. Add the audio-only stream resolver using the validated VISIONOS player request profile; test format selection against saved, sanitized response fixtures.
5. Add playlist/album collection adapters with continuation and incremental loading.
6. Connect resolved audio to the existing AVFoundation player, then run live-network and physical-device checks separately.

No live-network or physical-device validation is implied by this design note.


## User clarification — discovery source

The user explicitly chose ordinary **YouTube** search only. Do not use YouTube Music-specific search/browse endpoints, FEmusic payloads, or YouTube Music-only catalog APIs. The product remains a music player, but discovery comes from ordinary YouTube results. Reuse the VOD plugin's proven YouTube search/browse and player request behavior, adapting video and playlist results into music tracks and collections.


## First implementation boundary

- Search and playlist discovery use ordinary YouTube WEB InnerTube (`search` and `browse`) only.
- The search parser accepts the standard video renderers and playlist renderers/lockups. It does not send YouTube Music-only payloads.
- Search and playlist continuation tokens are retained by the catalog session for subsequent page requests.
- Audio playback uses the previously tested VISIONOS player request profile (client name 101, version 1.02, visitorData) and filters to direct AAC audio/mp4 adaptive formats compatible with the iOS AVPlayer path. No video+audio format or WebM/Opus stream is selected.
- Live-network and physical-device checks remain outstanding until explicitly completed.

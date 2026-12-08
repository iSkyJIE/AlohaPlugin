# Music core integration checkpoint

This checkpoint integrates the upstream music catalog/search layer from
`jo32/tvbox-silicon` revision `ab364b60a1eedafb7d8002178d541f01ec83d8ec`
into the standalone AlohaPlugin framework.

The compiled target now includes the upstream catalog models, search ranking and
matching, provider/network abstractions, provider health tracking, QQ Music,
NetEase Cloud Music, Migu and Kuwo song catalogs, and QQ/NetEase collection
catalog adapters. The plugin home view exposes song, album, playlist and combined
search.

This is an incremental port, not a claim that playback resolution, downloads,
timed lyrics, or the four original player interfaces have been completed. Those
remain separate integration stages. The GPL-3.0 license and upstream source
snapshot remain in the repository.

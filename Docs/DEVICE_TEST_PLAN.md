# Device validation plan

The following must be checked on a physical Gnoix installation after the first successful package build.

## Plugin lifecycle
- Install the ZIP through Gnoix's plugin manager.
- Confirm the loader reports `aloha.music` as loaded, not merely discovered.
- Confirm the Music module appears once, opens, survives tab changes and can be disabled/re-enabled after restart.
- Confirm the full player presenter and mini-player use the same playback state.

## Audio
- Test HTTPS MP3/AAC/HLS stream playback, pause/resume, seeking, queue next/previous.
- Lock the device and verify audio continues.
- Verify lock-screen title, artist, elapsed time, play/pause and next/previous commands.
- Test interruption (phone call, Siri, route change) and Bluetooth/AirPlay output.

## Layout
- iPhone portrait and landscape.
- iPhone Duo folded and expanded.
- Dynamic Type and Reduce Motion.
- VoiceOver labels for all transport controls.

## Upstream parity
- Compare the Standard, Glass, Studio and Turntable screens with the pinned upstream revision at matching device sizes.
- Verify original transitions, artwork treatment, queue/shelf interactions and lyrics panels.
- Verify catalog/search/provider behavior for QQ, NetEase, Migu and Kuwo.
- Record screenshots and video for each skin and each device posture.

A CI build is not a substitute for these runtime checks.

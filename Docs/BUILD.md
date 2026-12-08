# Building the installable plugin

GitHub Actions builds against the exact `GnoixPluginKit` framework from the Gnoix `main` checkout. The workflow uses macOS/Xcode, installs the host's CocoaPods dependencies, builds the PluginKit framework, generates the standalone AlohaPlugin framework project with XcodeGen, and packages the result as `AlohaPlugin.gnoixplugin.zip`.

The package contains:
- `manifest.json` with plugin ID `aloha.music`, API version 1 and entry class `AlohaPluginEntry`
- `AlohaPlugin.framework`
- `Frameworks/GnoixPluginKit.framework` for runtime contract resolution

Download the `AlohaPlugin-iOS` artifact from the workflow run. The archive is an unsigned framework package: Gnoix's external plugin loader is responsible for applying the host's signing identity before loading it.

A successful CI build proves compile/package integrity only. It does not prove runtime installation, audio playback, provider access, or parity with the upstream player skins; those require host-device testing.

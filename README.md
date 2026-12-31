# katana-a-go-go

A native Mac app to control the Boss Katana:GO, a bit more useful than whatever comes out of the box.

```
Apps/macOS/           the Mac app, only a window around KatanaUI
Sources/KatanaCore/   the amp's language, the client and a simulated amp
Sources/KatanaMIDI/   the connection through Core MIDI, USB or Bluetooth
Sources/KatanaAudio/  the sound of the amp over USB, for the tuner
Sources/KatanaUI/     the screens and their logic, built with TCA. Works on macOS and iOS
Sources/katana-probe/ command line check, reads the preset names and nothing else
assets/graphics/      not in git, the big originals of the pictures in Artwork.xcassets
```

## Quick start

```bash
swift test

# with the amp plugged in, reads the preset names and changes nothing
swift run katana-probe

# generate the Xcode project and open it. Xcode asks to trust the TCA macros the first time.
cd Apps/macOS && xcodegen && open Katana.xcodeproj
```

No amp around? Pick "Use the simulated amp" in the app, or start it with `--simulated` or `--simulated-bass`.

**Close Boss Tone Studio before connecting**, and back up your presets with it first. The app never writes to your saved presets, but this protocol is not official and it's better to be safe.

## Prerequisites

- Xcode 27
- [XcodeGen](https://github.com/yonaskolb/XcodeGen), `brew install xcodegen`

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

## Huge thanks

BOSS doesn't publish how the Katana:GO talks, so this app exists because other people worked it out first and shared it:

- [gpassera](https://github.com/gpassera), for [katana-go-editor](https://github.com/gpassera/katana-go-editor), a complete editor in one web page. It showed us where every setting lives, and how to read and write it.
- [Henryforce](https://github.com/Henryforce), for [KatanaSwift](https://github.com/Henryforce/KatanaSwift) (Apache 2.0). Its [address table](https://github.com/Henryforce/KatanaSwift/blob/main/SupportingFiles/KATANA_MIDI_ADDRESSES.md) is the one we check ours against, and it helped with the drive types and the settings of the effects.
- [Pyrrhu5](https://github.com/Pyrrhu5), for [boss-katana-go](https://github.com/Pyrrhu5/boss-katana-go) (GPL 3.0), on how the amp works over Bluetooth, and how to record what the BOSS app says to it.
- The people of [VGuitarForums](https://www.vguitarforums.com/smf/index.php?topic=37162.0), where we found the message that turns on the tuner of the amp.
- [katana-dev](https://github.com/katana-dev/docs), and [haze](https://github.com/wiktor-jozwiak/haze) by [wiktor-jozwiak](https://github.com/wiktor-jozwiak), for what they share about the rest of the Katana family.

The names, ranges and units of the settings come from two documents by Roland, the [parameter guide of the Katana:GO](https://static.roland.com/assets/media/pdf/KATANA_GO_parameter_eng01_W.pdf) and the [MIDI implementation of the GX-100](https://static.roland.com/assets/media/pdf/GX-100_MIDI_Implementation.pdf).

The screens are built with [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture) by [Point-Free](https://www.pointfree.co).

We learned the facts from these projects and wrote our own code.

## License

[MIT](LICENSE). Use it, change it and share it, only keep the copyright notice.

This is not a product of BOSS or Roland, and they have nothing to do with it. BOSS, KATANA and the names of the effects belong to their owners.

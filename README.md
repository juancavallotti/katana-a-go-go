# katana-a-go-go

Katana a Go Go, a native Mac app to control the Boss Katana:GO, a bit more useful than whatever comes out of the box.

> [!IMPORTANT]
> **This is not an official app.** It's not made, endorsed or supported by BOSS or Roland, and they have nothing to do with it. Please don't ask them for help with it. The official app is BOSS Tone Studio.

## Installation

1. Download the installer: [Katana-a-Go-Go.dmg](dist/Katana-a-Go-Go.dmg) (unofficial, not from BOSS)
2. Open it and drag Katana a Go Go to Applications.
3. Plug the amp with a USB-C cable, and open the app.

It needs macOS 14 or newer, and works on Apple silicon and Intel. The first time you open the tuner, macOS asks for the microphone: that's how the app hears the amp, nothing is recorded.

## Keep your own sounds

Besides the 30 presets of the amp, the app has My Sounds: save what you are hearing with a name, as many as you want, and load it with one click. They live in the app and only change what you are playing, the presets on the amp stay how they are. Guitar and bass have their own.

## Let an AI agent help with your sound

The app comes with an MCP server, so an AI agent can see the sound that's playing, change it and explain what it did. You see the knobs move, and one button undoes all of it. It can also find and load your sounds, and save a new one when you like the result. It never touches the presets on the amp, and it only works while the app is open.

Click on AI Agent in the app: it has the URL of the server ready to copy, and the command for Claude Code. When an agent gets there it tells you. The URL only works on your own computer and it has a private key inside, so keep it to yourself.

Some agents can only start a program, and for those there's this one:

```bash
claude mcp add --scope user katana -- "/Applications/Katana a Go Go.app/Contents/MacOS/katana-mcp"
```

 Then ask for something like "make it warmer, with a bit of room".

## On the iPhone

There's an iPhone app too, with the amp in the middle and a pedalboard on each side, swipe to go from one to the other. It's not in the App Store, you have to build it yourself. It needs iOS 26, and it talks to the amp over Bluetooth or USB-C.

**It's new, and we haven't tried it with a real amp yet**, only with the simulated one. It starts locked, so it only looks until you say otherwise.

## What's inside

```
Apps/macOS/           the Mac app, only a window around KatanaUI
Apps/iOS/             the iPhone app, also only a window
Sources/KatanaCore/   the amp's language, the client and a simulated amp
Sources/KatanaMIDI/   the connection through Core MIDI, USB or Bluetooth
Sources/KatanaAudio/  the sound of the amp over USB, for the tuner and to hear it here
Sources/KatanaAgent/  what the AI agents can see and do, and how they get to the app
Sources/KatanaUI/     the screens and their logic, built with TCA. Works on macOS and iOS
Sources/katana-mcp/   the program the agents start, it only passes messages to the app
Sources/katana-probe/ command line check, reads the preset names and nothing else
scripts/              builds the installer
dist/                 the installer people download
assets/graphics/      not in git, the big originals of the pictures in Artwork.xcassets
```

## Quick start

```bash
swift test

# with the amp plugged in, reads the preset names and changes nothing
swift run katana-probe

# generate the Xcode project and open it. Xcode asks to trust the TCA macros the first time.
cd Apps/macOS && xcodegen && open Katana.xcodeproj

# the same for the iPhone, from the root again. For a real phone, pick your team in Signing & Capabilities
cd Apps/iOS && xcodegen && open KatanaPhone.xcodeproj
```

No amp around? Pick "Use the simulated amp" in the app, or start it with `--simulated` or `--simulated-bass`.

**Close Boss Tone Studio before connecting**, and back up your presets with it first. The app never writes to your saved presets, but this protocol is not official and it's better to be safe.

## Building the installer

```bash
# signed, but macOS still warns about it. Good to try the script
scripts/build_installer.sh

# signed and notarized, leaves the one we share in dist/Katana-a-Go-Go.dmg
scripts/build_installer.sh --notarize
```

You need a Developer ID certificate in your keychain, and the same Apple account in Xcode. **Neither ever goes in the repo.**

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

BOSS, KATANA and the names of the effects belong to their owners.

import Foundation
import KatanaCore
import KatanaMIDI

//a first look at the amp. It only asks questions, by default we don't write a single byte to it.
//  --hello      announce ourselves like an editor does, in case the amp doesn't answer without it
//  --dump FILE  save the settings of the 60 presets as json. It's not a backup, there are parts we don't read yet
//  --watch SECONDS  print what the amp says on its own while somebody touches it
//  --simulated  use the amp that lives in memory

let isSimulated = CommandLine.arguments.contains("--simulated")
let sayHello = CommandLine.arguments.contains("--hello")

print("MIDI ports on this Mac:")
MIDIPort.all().forEach { print("  \($0.name)") }

do {
    let transport: any AmpTransport = isSimulated ? SimulatedAmp() : try CoreMIDITransport.firstKatana()
    let client = KatanaClient(transport: transport, lookOnly: !sayHello)

    print("\nConnecting to \(client.ampName)...")
    try await client.connect()

    //the raw bytes too, the first time we want to see everything.
    let memory = try await client.read(AmpMemoryMap.currentMemory, length: 1)
    print("Current memory: \(memory.hexString)")

    for block in [SoundBlock.name, .amp, .switches] {
        let bytes = try await client.read(block.address(), length: block.length)
        print("\(block): \(bytes.hexString)")
    }

    let sound = try await client.activeSound()
    let mode = InstrumentMode(ampType: sound[AmpPanel.type])
    print("Playing now: \(sound.name), looks like \(mode.rawValue) mode")

    if let flag = CommandLine.arguments.firstIndex(of: "--watch"), let seconds = Int(CommandLine.arguments[flag + 1]) {
        //here we want to know if the amp speaks on its own when somebody touches it.
        print("\nListening for \(seconds) seconds, change something on the amp...")
        let started = ContinuousClock().now
        let watching = Task {
            for await message in client.messages {
                guard case let .data(address, bytes) = message, ContinuousClock().now - started > .milliseconds(300) else { continue }
                print("  \((ContinuousClock().now - started).formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1))))  \(address): \(bytes.hexString)")
            }
        }
        try await Task.sleep(for: .seconds(seconds))
        watching.cancel()

        let memory = try await client.read(AmpMemoryMap.currentMemory, length: 1)
        print("Now on memory \(memory.hexString), \(try await client.activeSoundName())")
        await client.disconnect()
        exit(0)
    }

    for mode in InstrumentMode.allCases {
        print("\n\(mode.rawValue.capitalized) presets:")
        for slot in PresetSlot.all {
            print("  \(slot.label)  \(try await client.name(of: slot, in: mode))")
        }
    }

    if let flag = CommandLine.arguments.firstIndex(of: "--dump"), CommandLine.arguments.indices.contains(flag + 1) {
        let file = URL(filePath: CommandLine.arguments[flag + 1])
        print("\nReading the settings of every preset...")

        var dump: [String: [String: [UInt8]]] = [:]
        for mode in InstrumentMode.allCases {
            for slot in PresetSlot.all {
                let sound = try await client.savedSound(slot, in: mode)
                let blocks = SoundBlock.allCases.map { ("\($0)", sound.bytes(of: $0)) }
                dump["\(mode.rawValue) \(slot.label)"] = Dictionary(uniqueKeysWithValues: blocks)
            }
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try encoder.encode(dump).write(to: file)
        print("Saved to \(file.path())")
    }

    await client.disconnect()
} catch {
    print("\n\(error.localizedDescription)")
    exit(1)
}

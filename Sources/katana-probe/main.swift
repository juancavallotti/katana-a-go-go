import Foundation
import KatanaCore
import KatanaMIDI

//a first look at the amp. It only asks questions, by default we don't write a single byte to it.
//  --hello      announce ourselves like an editor does, in case the amp doesn't answer without it
//  --simulated  use the amp that lives in memory

let isSimulated = CommandLine.arguments.contains("--simulated")
let sayHello = CommandLine.arguments.contains("--hello")

print("MIDI ports on this Mac:")
MIDIPort.all().forEach { print("  \($0.name)") }

do {
    let transport: any AmpTransport = isSimulated ? SimulatedAmp() : try CoreMIDITransport.firstKatana()
    let client = KatanaClient(transport: transport)

    print("\nConnecting to \(client.ampName)...")
    try await client.connect(sayingHello: sayHello)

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

    for mode in InstrumentMode.allCases {
        print("\n\(mode.rawValue.capitalized) presets:")
        for slot in PresetSlot.all {
            print("  \(slot.label)  \(try await client.name(of: slot, in: mode))")
        }
    }

    await client.disconnect()
} catch {
    print("\n\(error.localizedDescription)")
    exit(1)
}

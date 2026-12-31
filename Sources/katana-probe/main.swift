import KatanaCore
import KatanaMIDI

//looks for the amp and reads the preset names. It never changes the preset nor any setting.

let isSimulated = CommandLine.arguments.contains("--simulated")

print("MIDI ports on this Mac:")
MIDIPort.all().forEach { print("  \($0.name)") }

do {
    let transport: any AmpTransport = isSimulated ? SimulatedAmp() : try CoreMIDITransport.firstKatana()
    let client = KatanaClient(transport: transport)

    print("\nConnecting to \(client.ampName)...")
    try await client.connect()

    print("Playing now: \(try await client.activeSoundName())")
    let current = try await client.currentSlot()

    for slot in PresetSlot.all {
        let name = try await client.name(of: slot)
        print("  \(slot == current ? "*" : " ") \(slot.label)  \(name)")
    }

    await client.disconnect()
} catch {
    print("\n\(error.localizedDescription)")
}

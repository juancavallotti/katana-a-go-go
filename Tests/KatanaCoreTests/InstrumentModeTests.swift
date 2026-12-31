import Testing
@testable import KatanaCore

struct InstrumentModeTests {

    @Test func bassMemoriesHaveTheirOwnPlace() {
        #expect(AmpMemoryMap.savedSound(PresetSlot.all[0], in: .bass).description == "24 40 00 00")
        #expect(AmpMemoryMap.savedSound(PresetSlot.all[29], in: .bass).description == "28 10 00 00")
        #expect(AmpMemoryMap.savedMemories.contains(AmpMemoryMap.savedSound(PresetSlot.all[29], in: .bass)))
    }

    /// The first time we talk to a real amp we only want to ask, this is what makes that promise true.
    @Test func aQuietConnectionOnlyAsks() async throws {

        let amp = SimulatedAmp()
        let client = KatanaClient(transport: amp, timing: KatanaClientTests.fast)
        try await client.connect(sayingHello: false)

        #expect(try await client.name(of: PresetSlot.all[4], in: .bass) == "Bass 2-B")
        await client.disconnect()

        #expect(amp.receivedMessages.allSatisfy { if case .request = $0 { true } else { false } })
    }
}

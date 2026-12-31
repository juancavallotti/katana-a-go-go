import Testing
@testable import KatanaCore

/// We run the real client against the simulated amp, so what gets tested is the whole conversation and not
/// only the pieces.
struct KatanaClientTests {

    //the real waits are for the real amp, here we want to be done quickly.
    static let fast = KatanaClient.Timing(
        replyTimeout: .milliseconds(40),
        readAttempts: 4,
        settleAfterLoad: .milliseconds(2),
        //only matters when something is broken, with 2 seconds it failed once on a busy machine.
        loadTimeout: .seconds(10)
    )

    func connect(to amp: SimulatedAmp, timing: KatanaClient.Timing = fast) async throws -> KatanaClient {
        let ret = KatanaClient(transport: amp, timing: timing)
        try await ret.connect()
        return ret
    }

    @Test func announcesItselfAndSaysGoodbye() async throws {

        let amp = SimulatedAmp()
        let client = try await connect(to: amp)
        await client.disconnect()

        #expect(amp.receivedMessages == [
            .data(address: AmpMemoryMap.editorMode, bytes: [1]),
            .data(address: AmpMemoryMap.editorMode, bytes: [0]),
        ])
    }

    /// Leaving with the tuner on would leave the amp stuck there.
    @Test func takesTheAmpOutOfTheTunerBeforeLeaving() async throws {

        let amp = SimulatedAmp()
        let client = try await connect(to: amp)
        try await client.setTunerMode(true)
        await client.disconnect()

        #expect(amp.receivedMessages == [
            .data(address: AmpMemoryMap.editorMode, bytes: [1]),
            .data(address: AmpMemoryMap.editorMode, bytes: [1]),
            .data(address: AmpMemoryMap.tunerMode, bytes: [1]),
            .data(address: AmpMemoryMap.tunerMode, bytes: [0]),
            .data(address: AmpMemoryMap.editorMode, bytes: [0]),
        ])
    }

    /// This is what kept the real amp from going into tuner mode.
    @Test func saysHelloAgainWhenTheAmpForgets() async throws {

        let amp = SimulatedAmp()
        let client = try await connect(to: amp)
        let hello = RolandMessage.data(address: AmpMemoryMap.editorMode, bytes: [1])

        try await client.lookAgain()
        #expect(amp.receivedMessages.filter { $0 == hello }.count == 1)

        amp.forgetTheEditor()
        try await client.lookAgain()
        #expect(amp.receivedMessages.filter { $0 == hello }.count == 2)
        #expect(try await client.read(AmpMemoryMap.editorMode, length: 1) == [1])
    }

    @Test func readsAllTheNamesWithoutSwitchingPresets() async throws {

        let amp = SimulatedAmp()
        let client = try await connect(to: amp)

        var names: [String] = []
        for slot in PresetSlot.all {
            names.append(try await client.name(of: slot))
        }

        #expect(names == SimulatedAmp.samplePresetNames)
        #expect(try await client.currentSlot() == PresetSlot.all[0])
    }

    @Test func loadsAPreset() async throws {

        let client = try await connect(to: SimulatedAmp())
        try await client.load(PresetSlot.all[7])

        #expect(try await client.currentSlot() == PresetSlot.all[7])
        #expect(try await client.activeSoundName() == SimulatedAmp.samplePresetNames[7])
    }

    /// The amp goes quiet after a preset change, longer than what a single read is willing to retry.
    @Test func waitsForTheAmpToComeBackAfterALoad() async throws {

        let amp = SimulatedAmp(quirks: .init(readsIgnoredAfterLoad: 6))
        let client = try await connect(to: amp)

        try await client.load(PresetSlot.all[4])
        #expect(try await client.currentSlot() == PresetSlot.all[4])
    }

    @Test func putsSplitRepliesBackTogether() async throws {

        let client = try await connect(to: SimulatedAmp(quirks: .init(longestReply: 7)))
        #expect(try await client.name(of: PresetSlot.all[3]) == "Edge of Breakup")
    }

    @Test func parallelReadsDontGetMixedUp() async throws {

        let client = try await connect(to: SimulatedAmp())

        let names = try await withThrowingTaskGroup(of: (Int, String).self) { group in
            for slot in PresetSlot.all {
                group.addTask { (slot.index, try await client.name(of: slot)) }
            }
            return try await group.reduce(into: [Int: String]()) { $0[$1.0] = $1.1 }
        }

        #expect(PresetSlot.all.map { names[$0.index] } == SimulatedAmp.samplePresetNames)
    }

    @Test func givesUpOnAnAmpThatNeverAnswers() async throws {

        let amp = SimulatedAmp(quirks: .init(readsIgnoredAfterLoad: .max))
        let client = try await connect(to: amp)
        try await client.write([1], to: AmpMemoryMap.currentMemory)

        await #expect(throws: KatanaError.noAnswer(AmpMemoryMap.currentMemory)) {
            try await client.currentSlot()
        }
    }

    /// This one protects the user's presets, so we also try to get in by starting just before the saved memories.
    @Test func neverWritesToSavedMemories() async throws {

        let amp = SimulatedAmp()
        let client = try await connect(to: amp)
        let firstSaved = AmpMemoryMap.savedSound(PresetSlot.all[0])

        await #expect(throws: KatanaError.savedMemoryIsReadOnly(firstSaved)) {
            try await client.write([1], to: firstSaved)
        }

        let justBefore = firstSaved.advanced(by: -1)
        await #expect(throws: KatanaError.savedMemoryIsReadOnly(justBefore)) {
            try await client.write([1, 2], to: justBefore)
        }

        #expect(amp.receivedMessages.count == 1) //only the hello
    }

    @Test func tellsUsWhenThePresetChangesOnTheAmp() async throws {

        let amp = SimulatedAmp()
        let client = try await connect(to: amp)
        amp.pressPresetButton(PresetSlot.all[5])

        var messages = client.messages.makeAsyncIterator()
        #expect(await messages.next() == .data(address: AmpMemoryMap.currentMemory, bytes: [5]))
    }

    @Test func failsRightAwayWhenTheCableIsOut() async throws {

        let amp = SimulatedAmp()
        let client = try await connect(to: amp)
        amp.close()

        //once the messages finish, the client knows the amp is gone.
        for await _ in client.messages {}

        await #expect(throws: KatanaError.disconnected) {
            try await client.currentSlot()
        }
    }
}

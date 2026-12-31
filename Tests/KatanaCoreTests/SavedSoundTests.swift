import Foundation
import Testing
@testable import KatanaCore

struct SavedSoundTests {

    @Test func aSoundSurvivesTheFile() async throws {

        let client = KatanaClient(transport: SimulatedAmp(mode: .bass), timing: KatanaClientTests.fast)
        try await client.connect()
        let sound = try await client.activeSound()

        let copy = try JSONDecoder().decode(Sound.self, from: JSONEncoder().encode(sound))
        #expect(copy == sound)
    }

    /// A file from another version, or edited by hand, should never put garbage on the amp.
    @Test func whatWeDidntSaveIsLeftAlone() throws {

        let json = #"{"routing": [8, 5, 0], "amp": [1, 2], "switches": [255, 0, 0, 0, 0, 0, 0], "whatever": [1]}"#
        let sound = try JSONDecoder().decode(Sound.self, from: Data(json.utf8))

        let changes = sound.changes(from: Sound())
        #expect(changes.count == 1)
        #expect(changes.first?.address == SoundBlock.routing.address())
        #expect(changes.first?.bytes == [8, 5, 0])
    }

    @Test func bigValuesTravelInOnePiece() throws {

        let time = try #require(Pedal.delay1.knobs(in: Sound()).first { $0.isWide })
        var sound = Sound()
        sound[time] = 1

        let change = try #require(sound.changes(from: Sound()).first)
        let start = time.address.linear - change.address.linear
        #expect(start >= 0)
        #expect(start + 4 <= change.bytes.count)
    }

    @Test func theNameIsNotPartOfTheSound() {
        var renamed = Sound()
        renamed.apply(Array("HELLO".utf8), at: SoundBlock.name.address())
        #expect(renamed.soundsLike(Sound()))
    }

    /// The reason this exists: move things, go somewhere else, come back and find everything where we left it.
    @Test func bringsBackAKeptSound() async throws {

        let amp = SimulatedAmp(mode: .bass, quirks: .init(readsIgnoredAfterLoad: 1, longestReply: 64))
        let client = KatanaClient(transport: amp, timing: KatanaClientTests.fast)
        try await client.connect()

        var kept = try await client.activeSound()
        kept[SignalChain.chain] = 8
        kept[AmpPanel.gain] = 3
        for pedal in Pedal.board(for: .bass) { kept[pedal.switchParameter] = 1 }

        try await client.load(PresetSlot.all[7])
        try await client.load(PresetSlot.all[0])
        #expect(try await !client.activeSound().soundsLike(kept))

        try await client.play(kept)
        #expect(try await client.activeSound().soundsLike(kept))

        //and the saved one is still the original.
        #expect(try await !client.savedSound(PresetSlot.all[0], in: .bass).soundsLike(kept))
    }

    @Test func lookingOnlyDoesntPlayAnything() async throws {

        let client = KatanaClient(transport: SimulatedAmp(), timing: KatanaClientTests.fast, lookOnly: true)
        try await client.connect()
        var sound = try await client.activeSound()
        sound[AmpPanel.gain] = 1

        await #expect(throws: KatanaError.lookOnly) { try await client.play(sound) }
    }
}

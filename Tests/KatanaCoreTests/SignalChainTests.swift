import Testing
@testable import KatanaCore

struct SignalChainTests {

    func sound(_ mode: InstrumentMode, chain: Int) -> Sound {
        var ret = Sound()
        ret[AmpPanel.type] = AmpPanel.types(for: mode)[0].value
        ret[SignalChain.chain] = chain
        return ret
    }

    /// The order comes from the chain screen of the BOSS app.
    @Test func bassChainsMoveTheModAroundTheAmp() throws {

        let first = try #require(SignalChain.stages(of: sound(.bass, chain: 7)))
        #expect(first.prefix(7) == [.pedal(.noise), .pedal(.compressor), .pedal(.mod), .pedal(.booster), .pedal(.eq1), .pedal(.eq2), .amp])

        let second = try #require(SignalChain.stages(of: sound(.bass, chain: 8)))
        #expect(second.prefix(7) == [.pedal(.noise), .pedal(.compressor), .pedal(.booster), .pedal(.eq1), .pedal(.eq2), .amp, .pedal(.mod)])

        #expect(first.suffix(4) == second.suffix(4))
    }

    /// Also from the BOSS app, in the order of its list.
    static let guitarChains: [(name: String, before: [Pedal], after: [Pedal])] = [
        ("Chain 1", [.booster], [.mod, .fx, .delay1]),
        ("Chain 2-1", [.booster, .mod], [.fx, .delay1]),
        ("Chain 3-1", [.booster, .mod, .fx], [.delay1]),
        ("Chain 4-1", [.booster, .mod, .fx, .delay1], []),
        ("Chain 2-2", [.mod, .booster], [.fx, .delay1]),
        ("Chain 3-2", [.mod, .booster, .fx], [.delay1]),
        ("Chain 4-2", [.mod, .booster, .fx, .delay1], []),
    ]

    @Test(arguments: 0..<7) func guitarChainsAreLikeInTheBossApp(value: Int) throws {

        let expected = Self.guitarChains[value]
        #expect(SignalChain.chains(for: .guitar)[value] == (value, expected.name))

        //the EQs stay before the amp in this sound.
        let boards = try #require(SignalChain.boards(of: sound(.guitar, chain: value)))
        #expect(boards.before == [.noise] + expected.before + [.eq1, .eq2])
        #expect(boards.after == expected.after + [.delay2, .reverb])
    }

    @Test func theEQsGoOnEitherSideOfTheAmp() throws {

        var bass = sound(.bass, chain: 7)
        bass[Pedal.eq1.positionParameter!] = 1
        let stages = try #require(SignalChain.stages(of: bass))
        let amp = try #require(stages.firstIndex(of: .amp))
        #expect(stages[amp - 1] == .pedal(.eq2))
        #expect(stages[amp + 1] == .pedal(.eq1))
    }

    @Test func noPedalGetsLostInAChain() throws {

        for mode in InstrumentMode.allCases {
            for (value, _) in SignalChain.chains(for: mode) {
                let stages = try #require(SignalChain.stages(of: sound(mode, chain: value)))
                #expect(Set(stages) == Set(Pedal.board(for: mode).map { .pedal($0) } + [.amp]))
                #expect(stages.count == Set(stages).count)
            }
        }
    }

    @Test func theAmpSplitsThePedalsInTwoBoards() throws {

        let first = try #require(SignalChain.boards(of: sound(.bass, chain: 7)))
        #expect(first.before.contains(.mod))
        #expect(first.after == [.fx, .delay1, .delay2, .reverb])

        let second = try #require(SignalChain.boards(of: sound(.bass, chain: 8)))
        #expect(!second.before.contains(.mod))
        #expect(second.after.first == .mod)
    }

    @Test func weDontMakeUpAnOrder() {
        #expect(SignalChain.stages(of: sound(.guitar, chain: 7)) == nil)
        #expect(SignalChain.stages(of: sound(.bass, chain: 0)) == nil)
    }

    /// While looking, a chain changed in the BOSS app should show up by itself.
    @Test func lookingAgainAsksForTheChain() async throws {

        let amp = SimulatedAmp(mode: .bass)
        let client = KatanaClient(transport: amp, timing: KatanaClientTests.fast, lookOnly: true)
        try await client.connect()
        try await client.lookAgain()

        #expect(amp.receivedMessages.contains(.request(address: SignalChain.chain.address, length: 3)))
    }
}

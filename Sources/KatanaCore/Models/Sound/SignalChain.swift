/// The road the sound takes: which pedals come before the amp, which ones after, and the cabinet at the end.
public enum SignalChain {

    public enum Stage: Hashable, Identifiable, Sendable {
        case pedal(Pedal)
        case amp

        public var id: Self { self }
    }

    public static let chain = SoundParameter(.routing, 0, "Chain", 0...8)

    /// Guitar only, on bass all the presets have a 5 here and the manual doesn't mention it.
    public static let cabinet = SoundParameter(.routing, 1, "Cabinet", 0...3)

    /// The chains to choose from, as the value the amp uses and a name.
    ///
    /// The names and the order come from the chain screen of the BOSS app.
    public static func chains(for mode: InstrumentMode) -> [(value: Int, name: String)] {
        switch mode {
        case .guitar: guitarChains.enumerated().map { ($0.offset, "Chain \($0.element.name)") }
        case .bass: [(7, "Chain 1"), (8, "Chain 2")]
        }
    }

    /// NOTE: the manual names vintage, modern and deep, but the amp has 4 values and we can't tell which is which.
    /// Numbers are better than the wrong name.
    public static func cabinets(for mode: InstrumentMode) -> [(value: Int, name: String)] {
        switch mode {
        case .guitar: cabinet.range.map { ($0, "Type \($0 + 1)") }
        case .bass: []
        }
    }

    /// The seven for guitar, each one in the place of the value that the amp uses.
    ///
    /// NOTE: the BOSS app doesn't show the values. The guitar presets go from 0 to 6 and the bass follows with 7 and 8,
    /// so we take them in the same order as its list.
    private static let guitarChains: [(name: String, road: [Stage])] = [
        ("1", [.pedal(.booster), .amp, .pedal(.mod), .pedal(.fx), .pedal(.delay1)]),
        ("2-1", [.pedal(.booster), .pedal(.mod), .amp, .pedal(.fx), .pedal(.delay1)]),
        ("3-1", [.pedal(.booster), .pedal(.mod), .pedal(.fx), .amp, .pedal(.delay1)]),
        ("4-1", [.pedal(.booster), .pedal(.mod), .pedal(.fx), .pedal(.delay1), .amp]),
        ("2-2", [.pedal(.mod), .pedal(.booster), .amp, .pedal(.fx), .pedal(.delay1)]),
        ("3-2", [.pedal(.mod), .pedal(.booster), .pedal(.fx), .amp, .pedal(.delay1)]),
        ("4-2", [.pedal(.mod), .pedal(.booster), .pedal(.fx), .pedal(.delay1), .amp]),
    ]

    /// Nil when we don't know the order.
    ///
    /// NOTE: the noise suppressor is not on the chain screen of the BOSS app. We put it first, for now that's a guess.
    public static func stages(of sound: Sound) -> [Stage]? {
        switch (sound.mode, sound[chain]) {
        case let (.guitar, value) where guitarChains.indices.contains(value):
            //these two are at the end in all of them.
            [.pedal(.noise)] + guitarChains[value].road.flatMap { $0 == .amp ? aroundTheAmp(sound) : [$0] }
                + [.pedal(.delay2), .pedal(.reverb)]
        case (.bass, 7):
            [.pedal(.noise), .pedal(.compressor), .pedal(.mod), .pedal(.booster)] + aroundTheAmp(sound) + afterTheAmp
        case (.bass, 8):
            [.pedal(.noise), .pedal(.compressor), .pedal(.booster)] + aroundTheAmp(sound) + [.pedal(.mod)] + afterTheAmp
        default:
            nil
        }
    }

    /// The same road split where the amp is, one pedalboard for each side. Nil when we don't know the order.
    public static func boards(of sound: Sound) -> (before: [Pedal], after: [Pedal])? {
        guard let stages = stages(of: sound) else { return nil }
        let sides = stages.split(separator: .amp, maxSplits: 1, omittingEmptySubsequences: false).map { side in
            side.compactMap { if case let .pedal(pedal) = $0 { pedal } else { nil } }
        }
        return (sides[0], sides[1])
    }

    /// The BOSS app draws the amp and the EQs as one thing, each EQ says on which side it goes.
    private static func aroundTheAmp(_ sound: Sound) -> [Stage] {
        let eqs: [Pedal] = [.eq1, .eq2]
        let isAfter: (Pedal) -> Bool = { $0.positionParameter.map { sound[$0] == 1 } ?? false }
        return eqs.filter { !isAfter($0) }.map { .pedal($0) } + [.amp] + eqs.filter(isAfter).map { .pedal($0) }
    }

    private static let afterTheAmp: [Stage] = [
        .pedal(.fx), .pedal(.delay1), .pedal(.delay2), .pedal(.reverb),
    ]
}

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
    /// The two for bass come from the BOSS app. The guitar ones exist, but until we see them on a screen we don't
    /// know their order, so for now there's nothing to choose from.
    public static func chains(for mode: InstrumentMode) -> [(value: Int, name: String)] {
        switch mode {
        case .guitar: []
        case .bass: [(7, "Chain 1"), (8, "Chain 2")]
        }
    }

    /// NOTE: the manual names vintage, modern and deep, but the amp has 4 values and we can't tell which is which.
    /// Numbers are better than the wrong name.
    public static func cabinets(for mode: InstrumentMode) -> [(value: Int, name: String)] {
        switch mode {
        case .guitar: cabinet.range.map { ($0, "Cabinet \($0 + 1)") }
        case .bass: []
        }
    }

    /// Nil when we don't know the order.
    public static func stages(of sound: Sound) -> [Stage]? {
        switch (sound.mode, sound[chain]) {
        case (.bass, 7):
            [.pedal(.compressor), .pedal(.mod), .pedal(.booster), .amp] + afterTheAmp
        case (.bass, 8):
            [.pedal(.compressor), .pedal(.booster), .amp, .pedal(.mod)] + afterTheAmp
        default:
            nil
        }
    }

    private static let afterTheAmp: [Stage] = [
        .pedal(.fx), .pedal(.delay1), .pedal(.delay2), .pedal(.reverb),
    ]
}

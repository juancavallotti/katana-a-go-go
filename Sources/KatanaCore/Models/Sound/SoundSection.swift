/// A part of the sound with everything in it by name: the amp, the routing and each pedal.
///
/// The screens know where each knob goes and what's special about it. This is for those who only have words, like an
/// AI agent.
public struct SoundSection: Sendable {

    public struct Setting: Sendable {

        public let name: String
        public let parameter: SoundParameter
        /// The values with a name, nil when it's something that goes up and down.
        public let options: [(value: Int, name: String)]?

        init(_ name: String, _ parameter: SoundParameter, _ options: [(value: Int, name: String)]? = nil) {
            self.name = name
            self.parameter = parameter
            self.options = options ?? parameter.choices.map { $0.enumerated().map { ($0.offset, $0.element) } }
        }

        /// How a person would read it, "500 Hz" or "Tape Echo".
        public func text(for value: Int) -> String {
            options?.first { $0.value == value }?.name ?? parameter.text(for: value)
        }

        /// The value behind a text, nil when this setting doesn't have it.
        public func value(for text: String) -> Int? {
            let values = options?.map(\.value) ?? Array(parameter.range)
            return values.first { self.text(for: $0).lowercased() == text.lowercased() }
        }

        public func accepts(_ value: Int) -> Bool {
            options?.contains { $0.value == value } ?? parameter.range.contains(value)
        }
    }

    public let name: String
    public let settings: [Setting]

    private static let offOn = [(value: 0, name: "Off"), (value: 1, name: "On")]

    /// The settings of a pedal depend on its type, so this has to be asked again after changing one.
    public static func all(in sound: Sound) -> [SoundSection] {
        [amp(sound.mode), routing(sound.mode)].filter { !$0.settings.isEmpty }
            + Pedal.board(for: sound.mode).map { pedal($0, in: sound) }
    }

    private static func amp(_ mode: InstrumentMode) -> SoundSection {

        let shapes = AmpPanel.shape.range.map { (value: $0, name: $0 == 0 ? "No shape" : "Shape \($0)") }
        let own = mode == .bass
            ? Setting("Shape", AmpPanel.shape, shapes)
            : Setting("Variation", AmpPanel.variation, offOn)

        return SoundSection(
            name: "Amp",
            settings: [Setting("Type", AmpPanel.type, AmpPanel.types(for: mode)), own]
                + AmpPanel.knobs(for: mode).map { Setting($0.name, $0) }
        )
    }

    private static func routing(_ mode: InstrumentMode) -> SoundSection {
        SoundSection(name: "Routing", settings: [
            Setting("Chain", SignalChain.chain, SignalChain.chains(for: mode)),
            Setting("Cabinet", SignalChain.cabinet, SignalChain.cabinets(for: mode)),
        ].filter { $0.options?.isEmpty == false })
    }

    private static func pedal(_ pedal: Pedal, in sound: Sound) -> SoundSection {
        SoundSection(
            name: pedal.name(in: sound.mode),
            settings: [Setting("On", pedal.switchParameter, offOn)]
                + [pedal.typeParameter.map { Setting("Type", $0, pedal.types(for: sound.mode)) }].compactMap { $0 }
                + pedal.settings(in: sound).map { Setting($0.name, $0) }
        )
    }
}

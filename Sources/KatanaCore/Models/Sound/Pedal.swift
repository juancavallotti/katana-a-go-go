/// The effects, as if each one was a pedal on the floor.
public enum Pedal: String, CaseIterable, Identifiable, Sendable {

    case booster = "Booster"
    case mod = "Mod"
    case fx = "FX"
    case delay1 = "Delay"
    case delay2 = "Delay 2"
    case reverb = "Reverb"

    public var id: Self { self }

    public var name: String { rawValue }

    /// NOTE: nobody has confirmed the order of the switches on a Katana:GO, it's inferred from a bigger Katana.
    public var switchParameter: SoundParameter {
        let offset = switch self {
        case .booster: 0
        case .mod: 1
        case .fx: 2
        case .delay1: 3
        case .delay2: 4
        case .reverb: 5
        }
        return SoundParameter(.switches, offset, "On", 0...1)
    }

    public var typeParameter: SoundParameter {
        switch self {
        case .booster: SoundParameter(.booster, 0, "Type", 0...30, style: .number)
        case .mod: SoundParameter(.modType, 0, "Type", 0...33)
        case .fx: SoundParameter(.fxType, 0, "Type", 0...33)
        case .delay1: SoundParameter(.delay1, 0, "Type", 0...7)
        case .delay2: SoundParameter(.delay2, 0, "Type", 0...7)
        case .reverb: SoundParameter(.reverb, 0, "Type", 0...4)
        }
    }

    /// The types to choose from, as the value the amp uses and a name.
    public var types: [(value: Int, name: String)] {
        switch self {
        case .booster:
            //the 31 drives have proper names, we just don't know them yet.
            typeParameter.range.map { ($0, "Drive \($0 + 1)") }
        case .mod, .fx:
            ModEffect.all.map { ($0.type, $0.name) }
        case .delay1, .delay2:
            numbered(["Digital", "Pan", "Stereo", "Analog", "Tape Echo", "Reverse", "Modulate", "SDE-3000"])
        case .reverb:
            numbered(["Plate", "Room", "Hall", "Spring", "Modulate"])
        }
    }

    /// The knobs change with the type of effect, that's why we need the sound here.
    public func knobs(in sound: Sound) -> [SoundParameter] {
        switch self {
        case .booster:
            [
                SoundParameter(.booster, 1, "Drive", 0...120),
                SoundParameter(.booster, 2, "Bottom", style: .centered(at: 50)),
                SoundParameter(.booster, 3, "Tone", style: .centered(at: 50)),
                SoundParameter(.booster, 6, "Level"),
            ]
        case .mod:
            ModEffect.knobs(for: sound[typeParameter], in: .mod)
        case .fx:
            ModEffect.knobs(for: sound[typeParameter], in: .fx)
        case .delay1:
            delayKnobs(.delay1)
        case .delay2:
            delayKnobs(.delay2)
        case .reverb:
            [
                SoundParameter(.reverb, 2, "Time", 0...99, style: .tenthsOfSecond),
                SoundParameter(.reverb, 3, "Pre-delay", 0...500, style: .milliseconds, isWide: true),
                SoundParameter(.reverb, 10, "Level"),
            ]
        }
    }

    private func delayKnobs(_ block: SoundBlock) -> [SoundParameter] {
        [
            SoundParameter(block, 1, "Time", 1...2000, style: .milliseconds, isWide: true),
            SoundParameter(block, 5, "Feedback"),
            SoundParameter(block, 7, "Level", 0...120),
        ]
    }

    private func numbered(_ names: [String]) -> [(value: Int, name: String)] {
        names.enumerated().map { ($0.offset, $0.element) }
    }
}

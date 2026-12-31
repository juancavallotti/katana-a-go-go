/// The effects, as if each one was a pedal on the floor.
public enum Pedal: String, CaseIterable, Identifiable, Sendable {

    //only for bass, on guitar the compressor is one of the MOD effects.
    case compressor = "Comp"
    case booster = "Booster"
    case mod = "Mod"
    case fx = "FX"
    case delay1 = "Delay"
    case delay2 = "Delay 2"
    case reverb = "Reverb"
    case eq1 = "EQ"
    case eq2 = "EQ 2"
    case noise = "Noise"

    public var id: Self { self }

    /// The pedals each mode has, in the order they go on the floor.
    public static func board(for mode: InstrumentMode) -> [Pedal] {
        allCases.filter { $0 != .compressor || mode == .bass }
    }

    public func name(in mode: InstrumentMode) -> String {
        self == .booster && mode == .bass ? "Drive" : rawValue
    }

    /// The EQs have way more than 4 knobs, so they come in a bigger box.
    public var isWide: Bool { self == .eq1 || self == .eq2 }

    /// The EQs can go right before the amp (0) or right after it (1).
    public var positionParameter: SoundParameter? {
        switch self {
        case .eq1: SoundParameter(.eq1, 0, "Position", 0...1, style: .choice(Self.positions))
        case .eq2: SoundParameter(.eq2, 0, "Position", 0...1, style: .choice(Self.positions))
        default: nil
        }
    }

    public var switchParameter: SoundParameter {
        //the last three keep the switch next to their own settings.
        let (block, offset): (SoundBlock, Int) = switch self {
        case .booster: (.switches, 0)
        case .mod: (.switches, 1)
        case .fx: (.switches, 2)
        case .delay1: (.switches, 3)
        case .delay2: (.switches, 4)
        case .reverb: (.switches, 5)
        case .compressor: (.switches, 6)
        case .eq1: (.eq1, 1)
        case .eq2: (.eq2, 1)
        case .noise: (.noise, 0)
        }
        return SoundParameter(block, offset, "On", 0...1)
    }

    /// Nil when there's only one kind.
    public var typeParameter: SoundParameter? {
        switch self {
        case .compressor: SoundParameter(.compressor, 0, "Type", 0...1)
        case .booster: SoundParameter(.booster, 0, "Type", 0...35)
        case .mod: SoundParameter(.modType, 0, "Type", 0...33)
        case .fx: SoundParameter(.fxType, 0, "Type", 0...33)
        case .delay1: SoundParameter(.delay1, 0, "Type", 0...7)
        case .delay2: SoundParameter(.delay2, 0, "Type", 0...7)
        case .reverb: SoundParameter(.reverb, 0, "Type", 0...4)
        case .eq1: SoundParameter(.eq1, 2, "Type", 0...1)
        case .eq2: SoundParameter(.eq2, 2, "Type", 0...1)
        case .noise: nil
        }
    }

    private static let positions = ["Before the amp", "After the amp"]

    private static let guitarDrives = [
        "Clean Boost", "Treble Boost", "Mid Boost", "Crunch OD", "Blues Drive", "Overdrive", "Natural OD", "Warm OD",
        "Turbo OD", "T-Scream", "Distortion", "Fat DS", "DST+", "Guv DS", "Rat", "Metal Zone", "Metal DS", "60s Fuzz",
        "Muff Fuzz", "Oct Fuzz", "HM-2", "Metal Core", "Centa OD",
    ]

    private static let bassDrives = [
        "Blues OD", "Natural", "Guv DS", "Metal Zone", "Muff Fuzz", "Booster", "Bass OD", "Bass DS", "Bass MT",
        "Bass Fuzz", "Bass Drv", "HiBand Drv", "Bass DI",
    ]

    /// The types to choose from, as the value the amp uses and a name.
    public func types(for mode: InstrumentMode) -> [(value: Int, name: String)] {
        switch self {
        case .booster:
            //one list for both modes, bass starts where guitar ends. The bass ones follow the order of the BOSS app, where
            //we saw 23 for the first one and 28 for the booster.
            let names = Self.guitarDrives + Self.bassDrives
            let mine = mode == .guitar ? Self.guitarDrives.indices : Self.guitarDrives.count..<names.count
            return mine.map { ($0, names[$0]) }
        case .compressor:
            return numbered(["Compressor", "Limiter"])
        case .mod, .fx:
            return ModEffect.available(in: mode).map { ($0.type, $0.name) }
        case .delay1, .delay2:
            return numbered(["Digital", "Pan", "Stereo", "Analog", "Tape Echo", "Reverse", "Modulate", "SDE-3000"])
        case .reverb:
            return numbered(["Plate", "Room", "Hall", "Spring", "Modulate"])
        case .eq1, .eq2:
            return numbered(["Parametric", "GE-10"])
        case .noise:
            return []
        }
    }

    /// The knobs change with the type of effect, that's why we need the sound here.
    public func knobs(in sound: Sound) -> [SoundParameter] {
        switch self {
        case .compressor:
            type(in: sound) == 0
                ? [
                    SoundParameter(.compressor, 2, "Sustain"),
                    SoundParameter(.compressor, 3, "Attack"),
                    SoundParameter(.compressor, 4, "Tone", style: .centered(at: 50)),
                    SoundParameter(.compressor, 5, "Level"),
                ]
                : [
                    SoundParameter(.compressor, 7, "Attack"),
                    SoundParameter(.compressor, 8, "Threshold"),
                    SoundParameter(.compressor, 10, "Release"),
                    SoundParameter(.compressor, 11, "Level"),
                ]
        case .booster:
            [
                SoundParameter(.booster, 1, "Drive", 0...120),
                SoundParameter(.booster, 2, "Bottom", style: .centered(at: 50)),
                SoundParameter(.booster, 3, "Tone", style: .centered(at: 50)),
                SoundParameter(.booster, 6, "Level"),
            ]
        case .mod:
            ModEffect.knobs(for: type(in: sound), in: .mod)
        case .fx:
            ModEffect.knobs(for: type(in: sound), in: .fx)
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
        case .eq1:
            hasSliders(in: sound) ? graphicKnobs(.graphic1) : parametricKnobs(.parametric1)
        case .eq2:
            hasSliders(in: sound) ? graphicKnobs(.graphic2) : parametricKnobs(.parametric2)
        case .noise:
            [SoundParameter(.noise, 1, "Threshold"), SoundParameter(.noise, 2, "Release")]
        }
    }

    /// Everything that can be changed for the type the pedal has now, the knobs included.
    ///
    /// This is the one list of what the amp can do. The screens draw it, and anything else that wants to work on a
    /// sound should start from here too.
    public func settings(in sound: Sound) -> [SoundParameter] {
        switch self {
        case .compressor:
            compressorSettings(isLimiter: type(in: sound) == 1)
        case .booster:
            knobs(in: sound) + [
                SoundParameter(.booster, 7, "Direct"),
                SoundParameter(.booster, 4, "Solo", 0...1, style: .choice(ModEffect.offOn)),
                SoundParameter(.booster, 5, "Solo Level"),
            ]
        case .mod:
            ModEffect.settings(for: type(in: sound), in: .mod)
        case .fx:
            ModEffect.settings(for: type(in: sound), in: .fx)
        case .delay1:
            delaySettings(.delay1, type: type(in: sound))
        case .delay2:
            delaySettings(.delay2, type: type(in: sound))
        case .reverb:
            knobs(in: sound) + [
                SoundParameter(.reverb, 11, "Direct"),
                SoundParameter(.reverb, 7, "Low Cut", 0...17, style: .lowCut),
                SoundParameter(.reverb, 8, "High Cut", 0...14, style: .highCut),
                SoundParameter(.reverb, 9, "Density", 0...10),
            ]
            //only the spring has a color.
            + (type(in: sound) == 3 ? [SoundParameter(.reverb, 12, "Color")] : [])
        case .eq1, .eq2:
            [positionParameter].compactMap { $0 } + knobs(in: sound)
        case .noise:
            knobs(in: sound)
        }
    }

    private func compressorSettings(isLimiter: Bool) -> [SoundParameter] {
        isLimiter
            ? [
                SoundParameter(.compressor, 6, "Model", 0...2, style: .choice(ModEffect.limiters)),
                SoundParameter(.compressor, 7, "Attack"),
                SoundParameter(.compressor, 8, "Threshold"),
                SoundParameter(.compressor, 9, "Ratio", 0...17, style: .choice(ModEffect.ratios)),
                SoundParameter(.compressor, 10, "Release"),
                SoundParameter(.compressor, 11, "Level"),
            ]
            : [
                SoundParameter(.compressor, 1, "Model", 0...6, style: .choice(ModEffect.compressors)),
                SoundParameter(.compressor, 2, "Sustain"),
                SoundParameter(.compressor, 3, "Attack"),
                SoundParameter(.compressor, 4, "Tone", style: .centered(at: 50)),
                SoundParameter(.compressor, 5, "Level"),
            ]
    }

    /// The graphic EQ is the only one that has sliders in place of knobs.
    public func hasSliders(in sound: Sound) -> Bool {
        isWide && type(in: sound) == 1
    }

    private func type(in sound: Sound) -> Int {
        typeParameter.map { sound[$0] } ?? 0
    }

    //in the order we want to see them: two rows of six, the level at the end of the first one.
    private func parametricKnobs(_ block: SoundBlock) -> [SoundParameter] {
        [
            SoundParameter(block, 0, "Low Cut", 0...17, style: .lowCut),
            SoundParameter(block, 1, "Low", 0...40, style: .centered(at: 20)),
            SoundParameter(block, 4, "Low Mid", 0...40, style: .centered(at: 20)),
            SoundParameter(block, 2, "LM Freq", 0...27, style: .frequency),
            SoundParameter(block, 3, "LM Q", 0...5, style: .bandWidth),
            SoundParameter(block, 10, "Level", 0...40, style: .centered(at: 20)),
            SoundParameter(block, 9, "High Cut", 0...14, style: .highCut),
            SoundParameter(block, 8, "High", 0...40, style: .centered(at: 20)),
            SoundParameter(block, 7, "High Mid", 0...40, style: .centered(at: 20)),
            SoundParameter(block, 5, "HM Freq", 0...27, style: .frequency),
            SoundParameter(block, 6, "HM Q", 0...5, style: .bandWidth),
        ]
    }

    private func graphicKnobs(_ block: SoundBlock) -> [SoundParameter] {
        ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k", "Level"].enumerated().map {
            SoundParameter(block, $0.offset, $0.element, 0...48, style: .halfDecibels(center: 24))
        }
    }

    private func delayKnobs(_ block: SoundBlock) -> [SoundParameter] {
        [
            SoundParameter(block, 1, "Time", 1...2000, style: .milliseconds, isWide: true),
            SoundParameter(block, 5, "Feedback"),
            SoundParameter(block, 7, "Level", 0...120),
        ]
    }

    private func delaySettings(_ block: SoundBlock, type: Int) -> [SoundParameter] {

        var ret = delayKnobs(block) + [
            SoundParameter(block, 8, "Direct"),
            SoundParameter(block, 6, "High Cut", 0...14, style: .highCut),
        ]
        let (pan, modulate, sde3000) = (1, 6, 7)

        if type == pan {
            ret.append(SoundParameter(block, 9, "Tap Time", style: .percent))
        }
        if type == modulate || type == sde3000 {
            ret += [SoundParameter(block, 10, "Mod Rate"), SoundParameter(block, 11, "Mod Depth")]
        }
        if type == sde3000 {
            let phases = ["Normal", "Inverse"]
            ret += [
                SoundParameter(block, 16, "Modulation", 0...1, style: .choice(ModEffect.offOn)),
                SoundParameter(block, 12, "Filter", 0...1, style: .choice(ModEffect.offOn)),
                SoundParameter(block, 13, "Range", 0...1, style: .choice(["8 kHz", "17 kHz"])),
                SoundParameter(block, 15, "Delay Phase", 0...1, style: .choice(phases)),
                SoundParameter(block, 14, "Feedback Phase", 0...1, style: .choice(phases)),
            ]
        }
        return ret
    }

    private func numbered(_ names: [String]) -> [(value: Int, name: String)] {
        names.enumerated().map { ($0.offset, $0.element) }
    }
}

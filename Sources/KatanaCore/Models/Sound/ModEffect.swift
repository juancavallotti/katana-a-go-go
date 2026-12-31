/// The effects that MOD and FX can turn into.
///
/// All of them share one long block, each with its own piece. A pedal has room for 4 knobs, so the ones people reach
/// for go there and the rest are marked with `inside`.
struct ModEffect {

    struct Setting {
        let offset: Int
        let name: String
        var range = 0...100
        var style = SoundParameter.Style.plain
        var isWide = false
        var isOnThePedal = true

        /// For the ones that don't get a knob on the pedal.
        var inside: Setting {
            var ret = self
            ret.isOnThePedal = false
            return ret
        }
    }

    let type: Int
    let name: String
    /// Some only exist for guitar or only for bass, nil means both.
    var mode: InstrumentMode?
    let settings: [Setting]

    static func available(in mode: InstrumentMode) -> [ModEffect] {
        all.filter { $0.mode == nil || $0.mode == mode }
    }

    static func knobs(for type: Int, in block: SoundBlock) -> [SoundParameter] {
        parameters(for: type, in: block) { $0.isOnThePedal }
    }

    static func settings(for type: Int, in block: SoundBlock) -> [SoundParameter] {
        parameters(for: type, in: block) { _ in true }
    }

    private static func parameters(for type: Int, in block: SoundBlock, where isIncluded: (Setting) -> Bool) -> [SoundParameter] {
        let effect = all.first { $0.type == type }
        return (effect?.settings ?? []).filter(isIncluded).map {
            SoundParameter(block, $0.offset, $0.name, $0.range, style: $0.style, isWide: $0.isWide)
        }
    }

    static let all: [ModEffect] = [
        .init(type: 0, name: "Chorus", settings: [
            knob(1, "Low Rate"), knob(2, "Low Depth"), halfMilliseconds(3, "Low Pre-delay").inside, knob(4, "Low Level").inside,
            Setting(offset: 0, name: "Crossover", range: 0...16, style: .frequencyFrom(7)).inside,
            knob(5, "High Rate"), knob(6, "High Depth"), halfMilliseconds(7, "High Pre-delay").inside, knob(8, "High Level").inside,
            knob(9, "Direct").inside,
        ]),
        .init(type: 1, name: "Flanger", settings: [
            knob(10, "Rate"), knob(11, "Depth"), knob(12, "Manual"), knob(13, "Resonance"),
            //from 55 to 800 Hz, but we don't know the steps in the middle, so for now they are only numbers.
            Setting(offset: 14, name: "Low Cut", range: 0...10, style: .numberOr("Flat")).inside,
            knob(15, "Level").inside, knob(16, "Direct").inside,
        ]),
        .init(type: 2, name: "Phaser", settings: [
            choice(17, "Stages", ["4 stages", "8 stages", "12 stages", "Bi-phase"]).inside,
            knob(18, "Rate"), knob(19, "Depth"), knob(20, "Manual").inside, knob(21, "Resonance"),
            Setting(offset: 22, name: "Step Rate", range: 0...101, style: .offAndUp).inside,
            knob(23, "Level"), knob(24, "Direct").inside,
        ]),
        .init(type: 3, name: "Uni-V", settings: [knob(25, "Rate"), knob(26, "Depth"), knob(27, "Level")]),
        .init(type: 4, name: "Tremolo", settings: [knob(28, "Wave"), knob(29, "Rate"), knob(30, "Depth"), knob(31, "Level")]),
        .init(type: 5, name: "Vibrato", settings: [knob(32, "Rate"), knob(33, "Depth"), knob(34, "Level")]),
        .init(type: 6, name: "Rotary", settings: [knob(35, "Rate"), knob(36, "Depth"), knob(37, "Level")]),
        .init(type: 7, name: "Ring Mod", settings: [
            choice(38, "Mode", ["Normal", "Intelligent"]).inside, knob(39, "Frequency"), knob(40, "Level"), knob(41, "Direct"),
        ]),
        .init(type: 8, name: "Slow Gear", settings: [knob(42, "Sens"), knob(43, "Rise Time"), knob(44, "Level")]),
        .init(type: 9, name: "Slicer", settings: [
            Setting(offset: 45, name: "Pattern", range: 0...19, style: .number),
            knob(46, "Rate"), knob(47, "Trigger"), knob(48, "Level"), knob(49, "Direct").inside,
        ]),
        .init(type: 10, name: "Compressor", mode: .guitar, settings: [
            choice(50, "Model", compressors).inside, knob(51, "Sustain"), knob(52, "Attack"), tone(53, "Tone"), knob(54, "Level"),
        ]),
        .init(type: 11, name: "Limiter", mode: .guitar, settings: [
            choice(55, "Model", limiters).inside, knob(56, "Attack"), knob(57, "Threshold"),
            choice(58, "Ratio", ratios).inside, knob(59, "Release"), knob(60, "Level"),
        ]),
        .init(type: 12, name: "Touch Wah", mode: .guitar, settings: touchWah(61)),
        .init(type: 13, name: "Auto Wah", settings: [
            choice(68, "Filter", wahFilters).inside,
            knob(69, "Frequency"), knob(70, "Peak"), knob(71, "Rate"), knob(72, "Depth"),
            knob(73, "Level").inside, knob(74, "Direct").inside,
        ]),
        .init(type: 14, name: "Graphic EQ", settings: [
            decibels(75, "31 Hz").inside, decibels(76, "62 Hz").inside, decibels(77, "125 Hz"), decibels(78, "250 Hz").inside,
            decibels(79, "500 Hz"), decibels(80, "1 kHz").inside, decibels(81, "2 kHz"), decibels(82, "4 kHz").inside,
            decibels(83, "8 kHz").inside, decibels(84, "16 kHz").inside, decibels(85, "Level"),
        ]),
        .init(type: 15, name: "Parametric EQ", settings: [
            Setting(offset: 86, name: "Low Cut", range: 0...17, style: .lowCut).inside,
            decibels(87, "Low"), decibels(90, "Low Mid"),
            Setting(offset: 88, name: "LM Freq", range: 0...27, style: .frequency).inside,
            Setting(offset: 89, name: "LM Q", range: 0...5, style: .bandWidth).inside,
            decibels(93, "High Mid"),
            Setting(offset: 91, name: "HM Freq", range: 0...27, style: .frequency).inside,
            Setting(offset: 92, name: "HM Q", range: 0...5, style: .bandWidth).inside,
            decibels(94, "High"),
            Setting(offset: 95, name: "High Cut", range: 0...14, style: .highCut).inside,
            decibels(96, "Level").inside,
        ]),
        .init(type: 16, name: "Guitar Sim", mode: .guitar, settings: [
            choice(97, "Change", [
                "Single to humbucker", "Humbucker to single", "Humbucker to half tone", "Single to hollow",
                "Humbucker to hollow", "Single to acoustic", "Humbucker to acoustic", "Piezo to acoustic",
            ]).inside,
            tone(98, "Low"), tone(99, "High"), knob(101, "Body"), knob(100, "Level"),
        ]),
        .init(type: 17, name: "Acoustic Sim", mode: .guitar, settings: [
            tone(104, "Low"), tone(102, "High"), knob(103, "Body"), knob(105, "Level"),
        ]),
        .init(type: 18, name: "Acoustic Processor", mode: .guitar, settings: [
            choice(106, "Body", ["Small", "Medium", "Bright", "Power"]).inside,
            tone(107, "Bass"), tone(108, "Middle"),
            Setting(offset: 109, name: "Mid Freq", range: 0...27, style: .frequency).inside,
            tone(110, "Treble"), tone(111, "Presence").inside, knob(112, "Level"),
        ]),
        .init(type: 19, name: "Wave Synth", mode: .guitar, settings: synth(113)),
        .init(type: 20, name: "Octave", mode: .guitar, settings: [
            choice(121, "Range", ["B1 to E6", "B1 to E5", "B1 to E4", "B1 to E3"]), knob(122, "Level"), knob(123, "Direct"),
        ]),
        .init(type: 21, name: "Heavy Octave", settings: [knob(124, "-1 Octave"), knob(125, "-2 Octaves"), knob(126, "Direct")]),
        .init(type: 22, name: "Pitch Shifter", settings: [
            choice(127, "Voices", voices).inside,
            choice(128, "Mode 1", pitchModes).inside, semitones(129, "Pitch 1"), tone(130, "Fine 1").inside,
            preDelay(131, "Pre-delay 1").inside, knob(135, "Level 1"), knob(144, "Feedback 1").inside,
            choice(136, "Mode 2", pitchModes).inside, semitones(137, "Pitch 2"), tone(138, "Fine 2").inside,
            preDelay(139, "Pre-delay 2").inside, knob(143, "Level 2"),
            knob(145, "Direct").inside,
        ]),
        .init(type: 23, name: "Harmonist", settings: [
            choice(146, "Voices", voices).inside,
            choice(147, "Harmony 1", harmonies), preDelay(148, "Pre-delay 1").inside, knob(152, "Level 1"),
            knob(159, "Feedback 1").inside,
            choice(153, "Harmony 2", harmonies), preDelay(154, "Pre-delay 2").inside, knob(158, "Level 2"),
            knob(160, "Direct").inside,
        ]),
        .init(type: 24, name: "Humanizer", settings: [
            choice(185, "Mode", ["Picking", "Auto"]).inside, choice(186, "Vowel 1", vowels).inside,
            choice(187, "Vowel 2", vowels).inside,
            knob(188, "Sens"), knob(189, "Rate"), knob(190, "Depth"), knob(191, "Manual").inside, knob(192, "Level"),
        ]),
        .init(type: 25, name: "Phaser 90E", mode: .guitar, settings: [choice(193, "Script", offOn).inside, knob(194, "Speed")]),
        .init(type: 26, name: "Flanger 117E", mode: .guitar, settings: [
            knob(195, "Manual"), knob(196, "Width"), knob(197, "Speed"), knob(198, "Regen"),
        ]),
        .init(type: 27, name: "DC-30", mode: .guitar, settings: [
            choice(199, "Effect", ["Chorus", "Echo"]).inside, knob(200, "Input"), knob(201, "Chorus"),
            Setting(offset: 202, name: "Echo Rate", range: 40...600, style: .milliseconds, isWide: true).inside,
            knob(206, "Echo"), knob(207, "Echo Volume").inside, knob(208, "Tone"),
            choice(209, "Output", ["D+E", "D/E"]).inside,
        ]),
        .init(type: 28, name: "Enhancer", mode: .bass, settings: [
            knob(210, "Sens"), knob(211, "Low"),
            //these two start counting from their own first frequency.
            Setting(offset: 212, name: "Low Freq", range: 0...6, style: .frequencyFrom(2)).inside,
            knob(213, "High"),
            Setting(offset: 214, name: "High Freq", range: 0...10, style: .frequencyFrom(16)).inside,
        ]),
        .init(type: 29, name: "Bass Sim", mode: .bass, settings: [
            choice(215, "Change", [
                "Passive to active", "Active to passive", "Single to humbucker", "Humbucker to single",
                "Solid to hollow", "Single to acoustic", "Humbucker to acoustic",
            ]).inside,
            tone(216, "Low"), tone(217, "High"), knob(219, "Body"), knob(218, "Level"),
        ]),
        //there are two more, 222 and 223, that Roland's guide doesn't mention. We leave them alone.
        .init(type: 30, name: "Defretter", mode: .bass, settings: [
            knob(220, "Sens"), knob(221, "Attack"), tone(224, "Tone"), knob(225, "Level"), knob(226, "Direct").inside,
        ]),
        .init(type: 31, name: "Bass Octave", mode: .bass, settings: [
            knob(227, "-1 Octave"), knob(228, "-2 Octaves"), knob(229, "Direct"),
        ]),
        .init(type: 32, name: "Bass Touch Wah", mode: .bass, settings: touchWah(230)),
        .init(type: 33, name: "Bass Synth", mode: .bass, settings: synth(237)),
    ]

    //guitar and bass have their own copy of these two, with the settings in the same order.
    private static func touchWah(_ start: Int) -> [Setting] {
        [
            choice(start, "Filter", wahFilters).inside, choice(start + 1, "Direction", ["Down", "Up"]).inside,
            knob(start + 2, "Sens"), knob(start + 3, "Frequency"), knob(start + 4, "Peak"), knob(start + 5, "Level"),
            knob(start + 6, "Direct").inside,
        ]
    }

    private static func synth(_ start: Int) -> [Setting] {
        [
            choice(start, "Wave", ["Saw", "Square"]).inside, knob(start + 1, "Cutoff"), knob(start + 2, "Resonance"),
            knob(start + 3, "Filter Sens").inside, knob(start + 4, "Filter Decay").inside, knob(start + 5, "Depth"),
            knob(start + 6, "Level"), knob(start + 7, "Direct").inside,
        ]
    }

    static let offOn = ["Off", "On"]
    static let compressors = ["BOSS Comp", "Hi-Band", "Light", "D-Comp", "Orange", "Fat", "Mild"]
    static let limiters = ["BOSS Limiter", "Rack 160D", "Vtg Rack U"]
    static let ratios = [
        "1:1", "1.2:1", "1.4:1", "1.6:1", "1.8:1", "2:1", "2.3:1", "2.6:1", "3:1",
        "3.5:1", "4:1", "5:1", "6:1", "8:1", "10:1", "12:1", "20:1", "INF:1",
    ]
    private static let wahFilters = ["LPF", "BPF"]
    private static let voices = ["1 voice", "2 voices"]
    private static let pitchModes = ["Fast", "Medium", "Slow", "Mono"]
    private static let vowels = ["a", "e", "i", "o", "u"]
    private static let harmonies = [
        "-2 oct", "-14th", "-13th", "-12th", "-11th", "-10th", "-9th", "-1 oct", "-7th", "-6th",
        "-5th", "-4th", "-3rd", "-2nd", "Unison", "+2nd", "+3rd", "+4th", "+5th", "+6th",
        "+7th", "+1 oct", "+9th", "+10th", "+11th", "+12th", "+13th", "+14th", "+2 oct", "User",
    ]

    private static func knob(_ offset: Int, _ name: String) -> Setting {
        Setting(offset: offset, name: name)
    }

    private static func tone(_ offset: Int, _ name: String) -> Setting {
        Setting(offset: offset, name: name, style: .centered(at: 50))
    }

    private static func decibels(_ offset: Int, _ name: String) -> Setting {
        Setting(offset: offset, name: name, range: 0...40, style: .centered(at: 20))
    }

    private static func semitones(_ offset: Int, _ name: String) -> Setting {
        Setting(offset: offset, name: name, range: 0...48, style: .centered(at: 24))
    }

    private static func choice(_ offset: Int, _ name: String, _ names: [String]) -> Setting {
        Setting(offset: offset, name: name, range: 0...(names.count - 1), style: .choice(names))
    }

    private static func halfMilliseconds(_ offset: Int, _ name: String) -> Setting {
        Setting(offset: offset, name: name, range: 0...80, style: .halfMilliseconds)
    }

    private static func preDelay(_ offset: Int, _ name: String) -> Setting {
        Setting(offset: offset, name: name, range: 0...300, style: .milliseconds, isWide: true)
    }
}

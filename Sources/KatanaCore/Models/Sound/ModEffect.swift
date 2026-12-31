/// The effects that MOD and FX can turn into.
///
/// All of them share one long block, each with its own piece. A pedal has room for 4 knobs so we picked the ones
/// people reach for, the rest can come later.
struct ModEffect {

    struct Knob {
        let offset: Int
        let name: String
        var range = 0...100
        var style = SoundParameter.Style.plain
    }

    let type: Int
    let name: String
    /// Some only exist for guitar or only for bass, nil means both.
    var mode: InstrumentMode?
    let knobs: [Knob]

    static func available(in mode: InstrumentMode) -> [ModEffect] {
        all.filter { $0.mode == nil || $0.mode == mode }
    }

    static func knobs(for type: Int, in block: SoundBlock) -> [SoundParameter] {
        let effect = all.first { $0.type == type }
        return (effect?.knobs ?? []).map { SoundParameter(block, $0.offset, $0.name, $0.range, style: $0.style) }
    }

    static let all: [ModEffect] = [
        .init(type: 0, name: "Chorus", knobs: [knob(1, "Low Rate"), knob(2, "Low Depth"), knob(5, "High Rate"), knob(6, "High Depth")]),
        .init(type: 1, name: "Flanger", knobs: [knob(10, "Rate"), knob(11, "Depth"), knob(12, "Manual"), knob(13, "Resonance")]),
        .init(type: 2, name: "Phaser", knobs: [knob(18, "Rate"), knob(19, "Depth"), knob(21, "Resonance"), knob(23, "Level")]),
        .init(type: 3, name: "Uni-V", knobs: [knob(25, "Rate"), knob(26, "Depth"), knob(27, "Level")]),
        .init(type: 4, name: "Tremolo", knobs: [knob(28, "Wave"), knob(29, "Rate"), knob(30, "Depth"), knob(31, "Level")]),
        .init(type: 5, name: "Vibrato", knobs: [knob(32, "Rate"), knob(33, "Depth"), knob(34, "Level")]),
        .init(type: 6, name: "Rotary", knobs: [knob(35, "Rate"), knob(36, "Depth"), knob(37, "Level")]),
        .init(type: 7, name: "Ring Mod", knobs: [knob(39, "Frequency"), knob(40, "Level"), knob(41, "Direct")]),
        .init(type: 8, name: "Slow Gear", knobs: [knob(42, "Sens"), knob(43, "Rise Time"), knob(44, "Level")]),
        .init(type: 9, name: "Slicer", knobs: [Knob(offset: 45, name: "Pattern", range: 0...19, style: .number), knob(46, "Rate"), knob(47, "Trigger"), knob(48, "Level")]),
        .init(type: 10, name: "Compressor", mode: .guitar, knobs: [knob(51, "Sustain"), knob(52, "Attack"), tone(53, "Tone"), knob(54, "Level")]),
        .init(type: 11, name: "Limiter", mode: .guitar, knobs: [knob(56, "Attack"), knob(57, "Threshold"), knob(59, "Release"), knob(60, "Level")]),
        .init(type: 12, name: "Touch Wah", mode: .guitar, knobs: [knob(63, "Sens"), knob(64, "Frequency"), knob(65, "Peak"), knob(67, "Level")]),
        .init(type: 13, name: "Auto Wah", knobs: [knob(69, "Frequency"), knob(70, "Peak"), knob(71, "Rate"), knob(72, "Depth")]),
        .init(type: 14, name: "Graphic EQ", knobs: [decibels(77, "125 Hz"), decibels(79, "500 Hz"), decibels(81, "2 kHz"), decibels(85, "Level")]),
        .init(type: 15, name: "Parametric EQ", knobs: [decibels(87, "Low"), decibels(90, "Low Mid"), decibels(93, "High Mid"), decibels(94, "High")]),
        .init(type: 16, name: "Guitar Sim", mode: .guitar, knobs: [tone(98, "Low"), tone(99, "High"), knob(101, "Body"), knob(100, "Level")]),
        .init(type: 17, name: "Acoustic Sim", mode: .guitar, knobs: [tone(104, "Low"), tone(102, "High"), knob(103, "Body"), knob(105, "Level")]),
        .init(type: 18, name: "Acoustic Processor", mode: .guitar, knobs: [tone(107, "Bass"), tone(108, "Middle"), tone(110, "Treble"), knob(112, "Level")]),
        .init(type: 19, name: "Wave Synth", mode: .guitar, knobs: [knob(114, "Cutoff"), knob(115, "Resonance"), knob(118, "Depth"), knob(119, "Level")]),
        .init(type: 20, name: "Octave", mode: .guitar, knobs: [Knob(offset: 121, name: "Range", range: 0...3, style: .number), knob(122, "Level"), knob(123, "Direct")]),
        .init(type: 21, name: "Heavy Octave", knobs: [knob(124, "-1 Octave"), knob(125, "-2 Octaves"), knob(126, "Direct")]),
        .init(type: 22, name: "Pitch Shifter", knobs: [semitones(129, "Pitch 1"), knob(135, "Level 1"), semitones(137, "Pitch 2"), knob(143, "Level 2")]),
        .init(type: 23, name: "Harmonist", knobs: [knob(152, "Voice 1"), knob(158, "Voice 2"), knob(160, "Direct")]),
        .init(type: 24, name: "Humanizer", knobs: [knob(188, "Sens"), knob(189, "Rate"), knob(190, "Depth"), knob(192, "Level")]),
        .init(type: 25, name: "Phaser 90E", mode: .guitar, knobs: [knob(194, "Speed")]),
        .init(type: 26, name: "Flanger 117E", mode: .guitar, knobs: [knob(195, "Manual"), knob(196, "Width"), knob(197, "Speed"), knob(198, "Regen")]),
        .init(type: 27, name: "DC-30", mode: .guitar, knobs: [knob(200, "Input"), knob(201, "Chorus"), knob(206, "Echo"), knob(208, "Tone")]),
        .init(type: 28, name: "Enhancer", mode: .bass, knobs: [knob(210, "Sens"), knob(211, "Low"), knob(213, "High")]),
        .init(type: 29, name: "Bass Sim", mode: .bass, knobs: [tone(216, "Low"), tone(217, "High"), knob(219, "Body"), knob(218, "Level")]),
        .init(type: 30, name: "Defretter", mode: .bass, knobs: []),
        .init(type: 31, name: "Bass Octave", mode: .bass, knobs: [knob(227, "-1 Octave"), knob(228, "-2 Octaves"), knob(229, "Direct")]),
        .init(type: 32, name: "Bass Touch Wah", mode: .bass, knobs: [knob(232, "Sens"), knob(233, "Frequency"), knob(234, "Peak"), knob(236, "Level")]),
        .init(type: 33, name: "Bass Synth", mode: .bass, knobs: [knob(238, "Cutoff"), knob(239, "Resonance"), knob(242, "Depth"), knob(243, "Level")]),
    ]

    private static func knob(_ offset: Int, _ name: String) -> Knob {
        Knob(offset: offset, name: name)
    }

    private static func tone(_ offset: Int, _ name: String) -> Knob {
        Knob(offset: offset, name: name, style: .centered(at: 50))
    }

    private static func decibels(_ offset: Int, _ name: String) -> Knob {
        Knob(offset: offset, name: name, range: 0...40, style: .centered(at: 20))
    }

    private static func semitones(_ offset: Int, _ name: String) -> Knob {
        Knob(offset: offset, name: name, range: 0...48, style: .centered(at: 24))
    }
}

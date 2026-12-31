/// What's on the front of the amp.
public enum AmpPanel {

    public static let gain = SoundParameter(.amp, 0, "Gain")
    public static let volume = SoundParameter(.amp, 1, "Volume")
    public static let bass = SoundParameter(.amp, 3, "Bass")
    public static let middle = SoundParameter(.amp, 4, "Middle")
    public static let treble = SoundParameter(.amp, 5, "Treble")
    public static let lowMid = SoundParameter(.amp, 6, "Low Mid")
    public static let lowMidFrequency = SoundParameter(.amp, 7, "Low Freq", 0...27, style: .frequency)
    public static let highMid = SoundParameter(.amp, 8, "High Mid")
    public static let highMidFrequency = SoundParameter(.amp, 9, "High Freq", 0...27, style: .frequency)
    public static let presence = SoundParameter(.amp, 10, "Presence")

    /// Guitar only.
    public static let variation = SoundParameter(.amp, 13, "Variation", 0...1)

    /// Bass only. NOTE: this one is a guess, the manual has a shape with 3 types and off, and this is the only byte
    /// that goes from 0 to 3 on the bass presets and is always 0 on the guitar ones.
    public static let shape = SoundParameter(.amp, 2, "Shape", 0...3)

    public static let type = SoundParameter(.amp, 12, "Type", 0...7)

    public static func knobs(for mode: InstrumentMode) -> [SoundParameter] {
        switch mode {
        case .guitar: [gain, volume, bass, middle, treble, presence]
        case .bass: [gain, volume, bass, lowMid, lowMidFrequency, highMid, highMidFrequency, treble]
        }
    }

    /// Nobody documents which number is which, we got here by looking at the names of the factory presets.
    public static func types(for mode: InstrumentMode) -> [(value: Int, name: String)] {
        switch mode {
        case .guitar: [(0, "Acoustic"), (1, "Clean"), (2, "Crunch"), (3, "Lead"), (4, "Brown")]
        case .bass: [(5, "Vintage"), (6, "Flat"), (7, "Modern")]
        }
    }
}

/// What's on the front of the amp.
public enum AmpPanel {

    public static let gain = SoundParameter(.amp, 0, "Gain")
    public static let volume = SoundParameter(.amp, 1, "Volume")
    public static let bass = SoundParameter(.amp, 3, "Bass")
    public static let middle = SoundParameter(.amp, 4, "Middle")
    public static let treble = SoundParameter(.amp, 5, "Treble")
    public static let presence = SoundParameter(.amp, 10, "Presence")

    public static let knobs = [gain, volume, bass, middle, treble, presence]

    //we know there are 5 for guitar but not which one is which, for now they are numbers.
    public static let type = SoundParameter(.amp, 12, "Type", 0...4, style: .number)
    public static let variation = SoundParameter(.amp, 13, "Variation", 0...1)
}

/// The addresses we know about.
///
/// None of this is official, it comes from people looking at the traffic. We only add an address here
/// once a feature needs it.
public enum AmpMemoryMap {

    /// Which memory is loaded. Writing to it loads another one.
    public static let currentMemory = AmpAddress(0x00, 0x00, 0x00, 0x00)

    /// 1 while an editor is connected, 0 when it leaves.
    public static let editorMode = AmpAddress(0x7F, 0x00, 0x00, 0x01)

    /// The sound we are hearing right now. Changes here are gone as soon as another memory is loaded.
    public static let activeSound = AmpAddress(0x20, 0x00, 0x00, 0x00)

    /// The name block has 4 bytes we don't understand yet and then 16 characters.
    public static let nameHeaderLength = 4
    public static let nameLength = 16

    /// Everything the user has saved lives in here, so this is the part we must not break.
    static let savedMemories = AmpAddress(0x20, 0x10, 0x00, 0x00)..<AmpAddress(0x7F, 0x00, 0x00, 0x00)

    /// Memories are laid out one after the other following the active sound, with the same layout inside.
    public static func savedSound(_ slot: PresetSlot, in mode: InstrumentMode = .guitar) -> AmpAddress {
        let step = AmpAddress(0x00, 0x10, 0x00, 0x00).linear
        return activeSound.advanced(by: (mode.firstMemory + slot.index + 1) * step)
    }
}

/// The pieces a sound is made of. The amp keeps each one in its own corner, and we read them one by one.
public enum SoundBlock: CaseIterable, Sendable {

    case name
    case routing
    case amp
    case switches
    case booster
    case compressor
    case modType
    case fxType
    case mod
    case fx
    case delay1
    case delay2
    case reverb
    case eq1
    case eq2
    case parametric1
    case parametric2
    case graphic1
    case graphic2
    case noise

    /// Where it starts, counting from the beginning of the sound.
    var offset: AmpAddress {
        switch self {
        case .name: AmpAddress(0, 0x00, 0x00, 0)
        case .routing: AmpAddress(0, 0x00, 0x10, 0)
        case .amp: AmpAddress(0, 0x00, 0x20, 0)
        case .switches: AmpAddress(0, 0x00, 0x30, 0)
        case .booster: AmpAddress(0, 0x00, 0x40, 0)
        case .compressor: AmpAddress(0, 0x00, 0x50, 0)
        case .modType: AmpAddress(0, 0x00, 0x60, 0)
        case .fxType: AmpAddress(0, 0x00, 0x70, 0)
        case .mod: AmpAddress(0, 0x01, 0x00, 0)
        case .fx: AmpAddress(0, 0x01, 0x10, 0)
        case .delay1: AmpAddress(0, 0x01, 0x20, 0)
        case .delay2: AmpAddress(0, 0x01, 0x30, 0)
        case .reverb: AmpAddress(0, 0x01, 0x40, 0)
        case .eq1: AmpAddress(0, 0x02, 0x60, 0)
        case .eq2: AmpAddress(0, 0x02, 0x70, 0)
        case .parametric1: AmpAddress(0, 0x03, 0x00, 0)
        case .parametric2: AmpAddress(0, 0x03, 0x10, 0)
        case .graphic1: AmpAddress(0, 0x03, 0x20, 0)
        case .graphic2: AmpAddress(0, 0x03, 0x30, 0)
        case .noise: AmpAddress(0, 0x03, 0x40, 0)
        }
    }

    public var length: Int {
        switch self {
        case .name: AmpMemoryMap.nameHeaderLength + AmpMemoryMap.nameLength
        case .routing: 3
        case .amp: 14
        case .switches: 7
        case .booster: 8
        case .compressor: 12
        case .modType, .fxType: 1
        case .mod, .fx: 245
        case .delay1, .delay2: 17
        case .reverb: 13
        case .eq1, .eq2, .noise: 3
        case .parametric1, .parametric2, .graphic1, .graphic2: 11
        }
    }

    public func address(in sound: AmpAddress = AmpMemoryMap.activeSound) -> AmpAddress {
        sound.advanced(by: offset.linear)
    }
}

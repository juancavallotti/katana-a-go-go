import Foundation

public enum KatanaError: Error, Equatable {

    case noAnswer(AmpAddress)
    case disconnected
    case lookOnly
    case savedMemoryIsReadOnly(AmpAddress)
    case presetDidNotLoad(PresetSlot)
    case soundDidNotStick
}

extension KatanaError: LocalizedError {

    public var errorDescription: String? {
        switch self {
        case .noAnswer:
            //while it's in the menu to choose the mode it's connected but it doesn't answer anything.
            "The amp is connected but it's not answering. If you were changing between guitar and bass, turn it off and on one more time. If not, close Boss Tone Studio and try again."
        case .disconnected:
            "The amp got disconnected."
        case .lookOnly:
            "I'm only looking, unlock the controls to change things on the amp."
        case let .savedMemoryIsReadOnly(address):
            "Refusing to write to \(address), that's where your saved presets live."
        case let .presetDidNotLoad(slot):
            "The amp didn't switch to \(slot.label)."
        case .soundDidNotStick:
            "The amp didn't take all the settings of your favorite."
        }
    }
}

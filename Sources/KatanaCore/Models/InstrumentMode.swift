/// The amp is either a guitar amp or a bass amp, you choose when turning it on. Each mode has its own memories.
public enum InstrumentMode: String, CaseIterable, Sendable {

    case guitar
    case bass

    /// Where its memories start counting, there are a few unused ones in between.
    var firstMemory: Int {
        switch self {
        case .guitar: 0
        case .bass: 35
        }
    }

    /// A number that's different for each of the 60 memories, that's also how the amp lays them out.
    public func memory(of slot: PresetSlot) -> Int {
        firstMemory + slot.index
    }

    /// We haven't found a way to ask the amp for the mode, but the bass ones are known to be the types above 4.
    public init(ampType: Int) {
        self = ampType > 4 ? .bass : .guitar
    }
}

/// One of the 30 memories: the banks A, B and C, with 10 slots each. Guitar and bass have 30 each, see `InstrumentMode`.
public struct PresetSlot: Hashable, Identifiable, Sendable {

    public static let banks = ["A", "B", "C"]
    public static let all = (0..<30).map { PresetSlot(uncheckedIndex: $0) }

    public let index: Int

    public init?(index: Int) {
        guard Self.all.indices.contains(index) else { return nil }
        self.index = index
    }

    private init(uncheckedIndex: Int) {
        self.index = uncheckedIndex
    }

    public var id: Int { index }

    //the amp counts them as A-1, B-1, C-1, A-2... so the next one in memory is in another bank.
    public var bank: String { Self.banks[index % Self.banks.count] }

    /// From 1 to 10, inside of its bank.
    public var number: Int { index / Self.banks.count + 1 }

    /// "A-2" is the second one of the bank A.
    public var label: String { "\(bank)-\(number)" }

    /// People also say it the other way around, "2-A" or "2a".
    public init?(label: String) {
        let text = label.uppercased().filter { $0.isLetter || $0.isNumber }
        guard let ret = Self.all.first(where: { text == "\($0.bank)\($0.number)" || text == "\($0.number)\($0.bank)" }) else { return nil }
        self = ret
    }

    //we wrap around, when playing it's nicer than getting stuck at the end.
    public var next: PresetSlot { Self.all[(index + 1) % Self.all.count] }
    public var previous: PresetSlot { Self.all[(index + Self.all.count - 1) % Self.all.count] }
}

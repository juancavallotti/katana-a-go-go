/// One of the 30 guitar memories, 10 banks with A, B and C.
///
/// NOTE: the amp has another 30 for bass, starting at index 35. For now we only handle guitar.
public struct PresetSlot: Hashable, Identifiable, Sendable {

    public static let slotsPerBank = 3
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

    public var bank: Int { index / Self.slotsPerBank + 1 }

    public var letter: String { ["A", "B", "C"][index % Self.slotsPerBank] }

    /// Same as the amp shows it, "2-A".
    public var label: String { "\(bank)-\(letter)" }

    //we wrap around, when playing it's nicer than getting stuck at the end.
    public var next: PresetSlot { Self.all[(index + 1) % Self.all.count] }
    public var previous: PresetSlot { Self.all[(index + Self.all.count - 1) % Self.all.count] }
}

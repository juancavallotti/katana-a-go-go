/// A 4 byte address inside the amp's memory.
///
/// Every byte is 7 bit, so plain integer math on the bytes doesn't work. We do the math on `linear` and
/// convert back, that way crossing a block boundary carries over properly.
public struct AmpAddress: Hashable, Comparable, Sendable {

    public let linear: Int

    public init(linear: Int) {
        self.linear = linear
    }

    public init(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8, _ b3: UInt8) {
        self.linear = [b0, b1, b2, b3].reduce(0) { ($0 << 7) | Int($1 & 0x7F) }
    }

    public var bytes: [UInt8] {
        [21, 14, 7, 0].map { UInt8((linear >> $0) & 0x7F) }
    }

    public func advanced(by offset: Int) -> AmpAddress {
        AmpAddress(linear: linear + offset)
    }

    public static func < (lhs: AmpAddress, rhs: AmpAddress) -> Bool {
        lhs.linear < rhs.linear
    }
}

extension AmpAddress: CustomStringConvertible {

    public var description: String { bytes.hexString }
}

extension Sequence where Element == UInt8 {

    /// The way everybody writes midi bytes, "F0 41 10".
    public var hexString: String {
        map { byte in
            let hex = String(byte, radix: 16, uppercase: true)
            return hex.count == 1 ? "0" + hex : hex
        }
        .joined(separator: " ")
    }
}

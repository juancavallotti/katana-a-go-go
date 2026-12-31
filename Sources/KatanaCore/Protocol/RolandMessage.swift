/// The two SysEx messages the amp understands.
public enum RolandMessage: Equatable, Sendable {

    /// RQ1, asks the amp for `length` bytes. The amp answers with one or more `.data` messages.
    case request(address: AmpAddress, length: Int)

    /// DT1, carries bytes. When we send it, it's a write. When the amp sends it, it's a reply or a change made on the amp.
    case data(address: AmpAddress, bytes: [UInt8])

    //roland, device id, and the 3 bytes that identify the katana go.
    private static let header: [UInt8] = [0xF0, 0x41, 0x10, 0x01, 0x05, 0x0D]
    private static let requestCommand: UInt8 = 0x11
    private static let dataCommand: UInt8 = 0x12

    public var bytes: [UInt8] {

        let command: UInt8
        let body: [UInt8]

        switch self {
        case let .request(address, length):
            command = Self.requestCommand
            //the size is written just like an address, 7 bits per byte.
            body = address.bytes + AmpAddress(linear: length).bytes
        case let .data(address, bytes):
            command = Self.dataCommand
            body = address.bytes + bytes
        }

        return Self.header + [command] + body + [Self.checksum(body), 0xF7]
    }

    /// Returns nil for anything that isn't a healthy message from this amp, there is plenty of other midi traffic we don't care about.
    public init?(bytes: [UInt8]) {

        //header, command, address, checksum and the closing F7.
        let minimumLength = Self.header.count + 1 + 4 + 2

        guard bytes.count >= minimumLength,
              bytes.starts(with: Self.header),
              bytes.last == 0xF7 else { return nil }

        let command = bytes[Self.header.count]
        let body = Array(bytes[(Self.header.count + 1)..<(bytes.count - 2)])

        guard body.allSatisfy({ $0 < 0x80 }),
              bytes[bytes.count - 2] == Self.checksum(body) else { return nil }

        let address = AmpAddress(body[0], body[1], body[2], body[3])
        let payload = Array(body.dropFirst(4))

        switch command {
        case Self.requestCommand where payload.count == 4:
            self = .request(
                address: address,
                length: AmpAddress(payload[0], payload[1], payload[2], payload[3]).linear
            )
        case Self.dataCommand:
            self = .data(address: address, bytes: payload)
        default:
            return nil
        }
    }

    static func checksum(_ body: [UInt8]) -> UInt8 {
        let sum = body.reduce(0) { $0 + Int($1) }
        return UInt8((128 - sum % 128) % 128)
    }
}

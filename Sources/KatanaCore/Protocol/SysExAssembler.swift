/// Midi hands us bytes in whatever chunks it likes, here we put the SysEx messages back together.
public struct SysExAssembler: Sendable {

    private var buffer: [UInt8] = []

    public init() {}

    /// Returns the messages that got completed by this chunk, the leftovers wait for the next one.
    public mutating func append(_ chunk: [UInt8]) -> [[UInt8]] {

        var ret: [[UInt8]] = []

        for byte in chunk {
            switch byte {
            case 0xF0:
                //if we were in the middle of something, it got cut off and there is no saving it.
                buffer = [byte]
            case 0xF7 where !buffer.isEmpty:
                ret.append(buffer + [byte])
                buffer = []
            case 0xF8...0xFF:
                //clock and friends are allowed to show up in the middle of a SysEx.
                continue
            case 0x80...:
                buffer = []
            default:
                if !buffer.isEmpty { buffer.append(byte) }
            }
        }

        return ret
    }
}

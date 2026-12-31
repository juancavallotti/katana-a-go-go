/// A pipe to an amp. It moves bytes and knows nothing about what they mean.
///
/// This is the seam between us and the hardware: Core MIDI on one side, the simulated amp on the other.
public protocol AmpTransport: Sendable {

    var name: String { get }

    /// Whatever the amp sends, in chunks of any size. It finishes when the amp goes away.
    /// Only one consumer is supported, and that is `KatanaClient`.
    var incoming: AsyncStream<[UInt8]> { get }

    func send(_ bytes: [UInt8]) throws

    func close()
}

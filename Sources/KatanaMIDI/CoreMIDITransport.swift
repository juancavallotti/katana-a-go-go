import CoreMIDI
import Foundation
import KatanaCore

/// The real pipe to the amp, for USB and for Bluetooth.
public final class CoreMIDITransport: AmpTransport, @unchecked Sendable {

    public enum Failure: LocalizedError, Equatable {

        case ampNotFound
        case noMIDI
        case coreMIDI(step: String, status: OSStatus)

        public var errorDescription: String? {
            switch self {
            case .ampNotFound:
                "I can't find the Katana. Is it on and plugged in, or paired over Bluetooth?"
            case .noMIDI:
                "The MIDI of this device is not working for the app. Close it, wait 10 seconds and open it again."
            case let .coreMIDI(step, status):
                "Could not \(step), Core MIDI says \(status)."
            }
        }
    }

    public let name: String
    public let incoming: AsyncStream<[UInt8]>

    private let port: MIDIPort
    private let continuation: AsyncStream<[UInt8]>.Continuation

    //these are written once in the init and core midi is fine with being called from any thread.
    private var client = MIDIClientRef()
    private var input = MIDIPortRef()
    private var output = MIDIPortRef()

    /// Connects to the first Katana it finds.
    public static func firstKatana() throws -> CoreMIDITransport {
        guard let port = MIDIPort.katanas().first else { throw isMIDIWorking ? Failure.ampNotFound : .noMIDI }
        return try CoreMIDITransport(port: port)
    }

    /// Without MIDI the list of ports is empty too, and we don't want to send people to look at their cable for that.
    private static var isMIDIWorking: Bool {
        var client = MIDIClientRef()
        guard MIDIClientCreateWithBlock("Katana a Go Go check" as CFString, &client, nil) == noErr else { return false }
        MIDIClientDispose(client)
        return true
    }

    public init(port: MIDIPort) throws {

        self.port = port
        self.name = port.name
        let (stream, continuation) = AsyncStream<[UInt8]>.makeStream()
        self.incoming = stream
        self.continuation = continuation

        //when the amp gets unplugged its endpoint is removed, we finish the stream so everybody finds out.
        let source = port.source
        try Self.check("open Core MIDI", MIDIClientCreateWithBlock("Katana a Go Go" as CFString, &client) { notification in
            //the ones the phone knows from before are not removed when they leave, they only go offline.
            if !MIDIPort.isAround(source) { continuation.finish() }
            guard notification.pointee.messageID == .msgObjectRemoved else { return }
            let removed = UnsafeRawPointer(notification).loadUnaligned(as: MIDIObjectAddRemoveNotification.self).child
            if removed == source { continuation.finish() }
        })

        do {
            try Self.check("open the input", MIDIInputPortCreateWithBlock(client, "in" as CFString, &input) { packets, _ in
                for packet in packets.unsafeSequence() {
                    continuation.yield(Self.bytes(of: packet))
                }
            })
            try Self.check("open the output", MIDIOutputPortCreate(client, "out" as CFString, &output))
            try Self.check("listen to \(port.name)", MIDIPortConnectSource(input, source, nil))
        } catch {
            MIDIClientDispose(client)
            throw error
        }
    }

    deinit {
        close()
    }

    public func send(_ bytes: [UInt8]) throws {

        //the packet list header needs some room besides the bytes.
        let size = bytes.count + 64
        let list = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<MIDIPacketList>.alignment)
        defer { list.deallocate() }

        let packets = list.bindMemory(to: MIDIPacketList.self, capacity: 1)
        let first = MIDIPacketListInit(packets)

        //in C this returns null when it doesn't fit, but Swift doesn't know that. We gave it enough room so it does.
        _ = MIDIPacketListAdd(packets, size, first, 0, bytes.count, bytes)

        try Self.check("send to \(name)", MIDISend(output, port.destination, packets))
    }

    public func close() {
        continuation.finish()
        //this takes the ports down with it, and disposing it twice only returns an error.
        MIDIClientDispose(client)
    }

    private static func bytes(of packet: UnsafePointer<MIDIPacket>) -> [UInt8] {
        //the data tuple claims to be 256 bytes but a packet can be longer, so we go by its length.
        let offset = MemoryLayout<MIDIPacket>.offset(of: \.data)!
        let data = UnsafeRawPointer(packet) + offset
        return Array(UnsafeRawBufferPointer(start: data, count: Int(packet.pointee.length)))
    }

    private static func check(_ step: String, _ status: OSStatus) throws {
        guard status == noErr else { throw Failure.coreMIDI(step: step, status: status) }
    }
}

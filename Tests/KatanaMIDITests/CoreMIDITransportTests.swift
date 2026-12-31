import CoreMIDI
import Foundation
import KatanaCore
import Testing
@testable import KatanaMIDI

/// Core MIDI lets us create virtual devices, so here we publish a fake Katana and talk to it through the
/// real system. That covers everything except the cable.
@Suite(.serialized)
struct CoreMIDITransportTests {

    @Test func hasAConversationThroughCoreMIDI() async throws {

        guard let device = VirtualKatana(amp: SimulatedAmp()) else {
            //some CI machines have no midi server, there is nothing to test against.
            print("No midi server here, skipping the conversation through Core MIDI.")
            return
        }
        defer { device.dispose() }

        let port = try #require(MIDIPort.katanas().first { $0.name == device.name })
        let client = KatanaClient(transport: try CoreMIDITransport(port: port))
        try await client.connect()

        #expect(try await client.name(of: PresetSlot.all[8]) == SimulatedAmp.samplePresetNames[8])

        try await client.load(PresetSlot.all[8])
        #expect(try await client.activeSoundName() == SimulatedAmp.samplePresetNames[8])

        //245 bytes is the longest block the amp has.
        let block = try await client.read(AmpMemoryMap.savedSound(PresetSlot.all[8]), length: 245)
        #expect(block.count == 245)

        await client.disconnect()
    }
}

private final class VirtualKatana: @unchecked Sendable {

    let name = "Test Katana \(UUID().uuidString.prefix(8))"

    private var client = MIDIClientRef()
    private var source = MIDIEndpointRef()
    private var destination = MIDIEndpointRef()

    init?(amp: SimulatedAmp) {

        guard MIDIClientCreateWithBlock("Virtual Katana" as CFString, &client, nil) == noErr,
              MIDISourceCreate(client, name as CFString, &source) == noErr else { return nil }

        let assembler = Assembler()
        let status = MIDIDestinationCreateWithBlock(client, name as CFString, &destination) { packets, _ in
            for packet in packets.unsafeSequence() {
                let offset = MemoryLayout<MIDIPacket>.offset(of: \.data)!
                let bytes = Array(UnsafeRawBufferPointer(
                    start: UnsafeRawPointer(packet) + offset,
                    count: Int(packet.pointee.length)
                ))
                for message in assembler.append(bytes) { try? amp.send(message) }
            }
        }
        guard status == noErr else { return nil }

        Task { [source] in
            for await bytes in amp.incoming {
                let size = bytes.count + 64
                let list = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 4)
                let packets = list.bindMemory(to: MIDIPacketList.self, capacity: 1)
                _ = MIDIPacketListAdd(packets, size, MIDIPacketListInit(packets), 0, bytes.count, bytes)
                MIDIReceived(source, packets)
                list.deallocate()
            }
        }
    }

    func dispose() {
        MIDIClientDispose(client)
    }

    //core midi calls us from a single thread, so there is no need for a lock.
    private final class Assembler: @unchecked Sendable {
        private var assembler = SysExAssembler()
        func append(_ bytes: [UInt8]) -> [[UInt8]] { assembler.append(bytes) }
    }
}

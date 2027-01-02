import Testing
@testable import KatanaCore

/// The expected bytes here were worked out by hand from the message format, so if the encoder drifts away
/// from the amp's language we find out before the amp does.
struct ProtocolTests {

    @Test func encodesAReadOfTheActivePresetName() {
        let message = RolandMessage.request(address: AmpMemoryMap.activeSound, length: 20)
        #expect(message.bytes.hexString == "F0 41 10 01 05 0D 11 20 00 00 00 00 00 00 14 4C F7")
    }

    @Test func encodesEditorMode() {
        let message = RolandMessage.data(address: AmpMemoryMap.editorMode, bytes: [1])
        #expect(message.bytes.hexString == "F0 41 10 01 05 0D 12 7F 00 00 01 01 7F F7")
    }

    @Test func encodesLoadingAPreset() {
        let message = RolandMessage.data(address: AmpMemoryMap.currentMemory, bytes: [3]) //A-2
        #expect(message.bytes.hexString == "F0 41 10 01 05 0D 12 00 00 00 00 03 7D F7")
    }

    @Test(arguments: [
        RolandMessage.request(address: AmpAddress(0x20, 0x01, 0x00, 0x00), length: 245), //needs 2 size bytes
        RolandMessage.data(address: AmpAddress(0x20, 0x00, 0x20, 0x00), bytes: [50, 0, 127]),
        RolandMessage.data(address: AmpAddress(0, 0, 0, 0), bytes: [0]), //checksum wraps to 0
    ])
    func decodesWhatItEncodes(_ message: RolandMessage) {
        #expect(RolandMessage(bytes: message.bytes) == message)
    }

    @Test func ignoresMessagesWeCannotTrust() {

        let healthy = RolandMessage.data(address: AmpMemoryMap.currentMemory, bytes: [3]).bytes

        var badChecksum = healthy
        badChecksum[badChecksum.count - 2] ^= 1
        var anotherModel = healthy
        anotherModel[5] = 0x33

        #expect(RolandMessage(bytes: badChecksum) == nil)
        #expect(RolandMessage(bytes: anotherModel) == nil)
        #expect(RolandMessage(bytes: Array(healthy.dropLast())) == nil)
        #expect(RolandMessage(bytes: []) == nil)
    }

    @Test func addressesCarryOverAt7Bits() {
        let address = AmpAddress(0x20, 0x01, 0x00, 0x7F).advanced(by: 1)
        #expect(address == AmpAddress(0x20, 0x01, 0x01, 0x00))
        #expect(address.description == "20 01 01 00")
    }

    @Test func assemblesMessagesSplitAnywhere() {

        let first = RolandMessage.data(address: AmpMemoryMap.currentMemory, bytes: [3]).bytes
        let second = RolandMessage.data(address: AmpMemoryMap.currentMemory, bytes: [4]).bytes
        let stream = first + second

        for cut in 0...stream.count {
            var assembler = SysExAssembler()
            let ret = assembler.append(Array(stream[..<cut])) + assembler.append(Array(stream[cut...]))
            #expect(ret == [first, second], "Cutting at \(cut) should not lose anything")
        }
    }

    @Test func assemblerSurvivesNoise() {

        let message = RolandMessage.data(address: AmpMemoryMap.currentMemory, bytes: [3]).bytes
        var assembler = SysExAssembler()

        //a note on, half a message, and a clock tick in the middle of the good one.
        let noise: [UInt8] = [0x90, 0x40, 0x7F] + message.prefix(5)
        let ticking = Array(message.prefix(8)) + [0xF8] + Array(message.dropFirst(8))

        #expect(assembler.append(noise + ticking) == [message])
    }
}

import Testing
@testable import KatanaMIDI

struct MIDIPortTests {

    /// We haven't seen the real port names yet, so we accept anything that mentions a Katana.
    @Test func findsTheKatanaAmongOtherPorts() {
        let names = ["Launchkey Mini", "KATANA:GO DAW CTRL", "KATANA:GO", "Katana Go Bluetooth"]
        #expect(MIDIPort.rankKatanas(names) == [2, 3, 1])
    }

    @Test func findsNothingWhenThereIsNoKatana() {
        #expect(MIDIPort.rankKatanas(["IAC Driver Bus 1"]).isEmpty)
    }

    /// Over Bluetooth the entity can be called just "Bluetooth", and then we'd never find the amp.
    @Test func putsTheNameOfTheDeviceInFront() {
        #expect(MIDIPort.fullName(entity: "Bluetooth", device: "KATANA:GO") == "KATANA:GO Bluetooth")
        #expect(MIDIPort.fullName(entity: "", device: "KATANA:GO") == "KATANA:GO")
        //over USB there's nothing to add.
        #expect(MIDIPort.fullName(entity: "KATANA:GO DAW CTRL", device: "KATANA:GO") == "KATANA:GO DAW CTRL")
    }
}

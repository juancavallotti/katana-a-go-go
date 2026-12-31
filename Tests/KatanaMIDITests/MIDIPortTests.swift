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
}

import Testing
@testable import KatanaCore

struct PresetSlotTests {

    @Test func labelsMatchTheAmp() {
        #expect(PresetSlot.all.count == 30)
        #expect(PresetSlot.all[0].label == "1-A")
        #expect(PresetSlot.all[3].label == "2-A")
        #expect(PresetSlot.all[29].label == "10-C")
    }

    @Test func rejectsWhatIsNotAGuitarPreset() {
        #expect(PresetSlot(index: -1) == nil)
        #expect(PresetSlot(index: 30) == nil)
    }

    @Test func wrapsAroundAtTheEnds() {
        #expect(PresetSlot.all[29].next == PresetSlot.all[0])
        #expect(PresetSlot.all[0].previous == PresetSlot.all[29])
    }

    @Test func savedSoundsFollowTheActiveOne() {
        #expect(AmpMemoryMap.savedSound(PresetSlot.all[0]).description == "20 10 00 00")
        #expect(AmpMemoryMap.savedSound(PresetSlot.all[7]).description == "21 00 00 00") //here the second byte rolls over
        #expect(AmpMemoryMap.savedSound(PresetSlot.all[29]).description == "23 60 00 00")
    }
}

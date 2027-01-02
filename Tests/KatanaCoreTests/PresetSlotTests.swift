import Testing
@testable import KatanaCore

struct PresetSlotTests {

    @Test func labelsMatchTheAmp() {
        #expect(PresetSlot.all.count == 30)
        #expect(PresetSlot.all[0].label == "A-1")
        #expect(PresetSlot.all[3].label == "A-2")
        #expect(PresetSlot.all[29].label == "C-10")
    }

    /// The label is how the agents ask for one, so it has to come back to the same place.
    @Test func understandsItsOwnLabels() {
        for slot in PresetSlot.all { #expect(PresetSlot(label: slot.label) == slot) }
        #expect(PresetSlot(label: "10c") == PresetSlot.all[29])
        #expect(PresetSlot(label: "A-11") == nil)
        #expect(PresetSlot(label: "") == nil)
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

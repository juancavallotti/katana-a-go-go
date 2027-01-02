import ComposableArchitecture
import Foundation
import KatanaCore
import Testing
@testable import KatanaUI

@MainActor
struct PresetsFeatureTests {

    let slots = PresetSlot.all

    @Test func tappingAPresetHighlightsItBeforeTheAmpConfirms() async {

        let store = TestStore(initialState: PresetsFeature.State()) { PresetsFeature() } withDependencies: {
            $0.ampClient.loadPreset = { _ in }
        }

        await store.send(.tapped(.preset(slots[4]))) {
            $0.loading = .preset(slots[4])
        }
        #expect(store.state.selected == .preset(slots[4]))

        await store.receive(.loadFinished(.preset(slots[4]))) {
            $0.current = slots[4]
            $0.loading = nil
        }
    }

    /// Flipping quickly should end up on the last one, no matter how slow the first one was.
    @Test func onlyTheLastTapCounts() async {

        let store = TestStore(initialState: PresetsFeature.State()) { PresetsFeature() } withDependencies: {
            $0.ampClient.loadPreset = { slot in
                if slot.index == 1 { try await Task.never() }
            }
        }

        await store.send(.tapped(.preset(slots[1]))) { $0.loading = .preset(slots[1]) }
        await store.send(.tapped(.preset(slots[2]))) { $0.loading = .preset(slots[2]) }
        await store.receive(.loadFinished(.preset(slots[2]))) {
            $0.current = slots[2]
            $0.loading = nil
        }
    }

    @Test func oldNewsDuringALoadAreIgnored() async {

        var state = PresetsFeature.State()
        state.current = slots[0]
        state.loading = .preset(slots[3])
        let store = TestStore(initialState: state) { PresetsFeature() }

        await store.send(.ampIsOn(slots[0]))
        #expect(store.state.selected == .preset(slots[3]))
    }

    @Test func aFailedLoadGoesBackToWhereTheAmpIs() async {

        var state = PresetsFeature.State()
        state.current = slots[0]
        let store = TestStore(initialState: state) { PresetsFeature() } withDependencies: {
            $0.ampClient.loadPreset = { throw KatanaError.presetDidNotLoad($0) }
            $0.ampClient.currentSlot = { PresetSlot.all[0] }
        }

        await store.send(.tapped(.preset(slots[2]))) { $0.loading = .preset(slots[2]) }
        await store.receive(.loadFailed("The amp didn't switch to C-1.")) {
            $0.loading = nil
            $0.problem = "The amp didn't switch to C-1."
        }
        await store.receive(.ampIsOn(slots[0]))
    }

    @Test func nextJumpsBetweenFavoritesWhenFiltered() async {

        var state = PresetsFeature.State()
        state.current = slots[9]
        state.filter = .favorites
        state.$favorites.withLock { $0 = [2, 9] }

        let store = TestStore(initialState: state) { PresetsFeature() } withDependencies: {
            $0.ampClient.loadPreset = { _ in }
        }

        //9 is the last favorite so it wraps around.
        await store.send(.nextTapped) { $0.loading = .preset(slots[2]) }
        await store.receive(.loadFinished(.preset(slots[2]))) {
            $0.current = slots[2]
            $0.loading = nil
        }
    }

    @Test func favoritesToggle() async {

        let store = TestStore(initialState: PresetsFeature.State()) { PresetsFeature() }

        await store.send(.favoriteTapped(.preset(slots[5]))) { $0.$favorites.withLock { $0 = [5] } }
        await store.send(.favoriteTapped(.preset(slots[5]))) { $0.$favorites.withLock { $0 = [] } }
    }

    private func guitar(gain: Int) -> Sound {
        var ret = Sound()
        ret[AmpPanel.type] = 1
        ret[AmpPanel.gain] = gain
        return ret
    }

    private func store(played: LockIsolated<[Sound]> = LockIsolated([])) -> TestStoreOf<PresetsFeature> {
        var state = PresetsFeature.State()
        state.mode = .guitar
        state.current = slots[0]
        let ret = TestStore(initialState: state) { PresetsFeature() } withDependencies: {
            $0.uuid = .incrementing
            $0.ampClient.loadPreset = { _ in }
            $0.ampClient.currentSlot = { PresetSlot.all[0] }
            $0.ampClient.play = { sound in played.withValue { $0.append(sound) } }
        }
        ret.exhaustivity = .off
        return ret
    }

    @Test func savesASoundAndComesBackToIt() async {

        let played = LockIsolated<[Sound]>([])
        let store = store(played: played)

        await store.send(.saved(name: "Lead", guitar(gain: 70)))
        let lead = PresetsFeature.Tone.mine(UUID(0))
        #expect(store.state.selected == lead)
        #expect(store.state.selectedName == "Lead")
        #expect(played.value.isEmpty)

        //a preset is always like the amp has it, nothing of ours goes on top.
        await store.send(.tapped(.preset(slots[0])))
        await store.receive(.loadFinished(.preset(slots[0])))
        #expect(store.state.selected == .preset(slots[0]))
        #expect(played.value.isEmpty)

        await store.send(.tapped(lead))
        await store.receive(.loadFinished(lead))
        #expect(played.value == [guitar(gain: 70)])

        await store.send(.updated(guitar(gain: 80)))
        #expect(store.state.library.sounds.map(\.sound) == [guitar(gain: 80)])
    }

    /// We ask the amp where it is every second, and the answer is always the preset that's under our sound.
    @Test func onlyAnotherPresetTakesOurSoundAway() async {
        let store = store()
        await store.send(.saved(name: "Lead", guitar(gain: 70)))
        await store.send(.ampIsOn(slots[0]))
        #expect(store.state.selected == .mine(UUID(0)))
        await store.send(.ampIsOn(slots[1]))
        #expect(store.state.selected == .preset(slots[1]))
    }

    @Test func aSoundThatDidNotArriveIsNotPlaying() async {
        let store = store()
        store.dependencies.ampClient.play = { _ in throw KatanaError.soundDidNotStick }
        await store.send(.saved(name: "Lead", guitar(gain: 70)))
        await store.send(.tapped(.preset(slots[0])))
        await store.receive(.loadFinished(.preset(slots[0])))
        await store.send(.tapped(.mine(UUID(0))))
        await store.receive(\.loadFailed)
        #expect(store.state.selected == .preset(slots[0]))
        #expect(store.state.problem != nil)
    }

    @Test func searchesAndFilters() async {

        let store = store()
        await store.send(.nameRead(slots[12], "80s ROCK LEAD"))
        await store.send(.saved(name: "Warm lead", guitar(gain: 1)))
        await store.send(.saved(name: "Jazz", guitar(gain: 2)))
        await store.send(.favoriteTapped(.mine(UUID(1))))
        #expect(store.state.visibleBanks.map(\.name) == ["A", "B", "C"])
        #expect(store.state.visibleBanks[0].presets.map(\.slot.index) == Array(stride(from: 0, to: 30, by: 3)))

        await store.send(.binding(.set(\.search, "LEAD ")))
        #expect(store.state.visiblePresets.map(\.slot) == [slots[12]])
        #expect(store.state.visibleSounds.map(\.name) == ["Warm lead"])

        await store.send(.binding(.set(\.search, "5a")))
        #expect(store.state.visiblePresets.map(\.slot) == [slots[12]])

        await store.send(.binding(.set(\.search, "")))
        await store.send(.binding(.set(\.filter, .favorites)))
        #expect(store.state.visiblePresets.isEmpty)
        #expect(store.state.visibleSounds.map(\.name) == ["Jazz"])

        await store.send(.binding(.set(\.filter, .mine)))
        #expect(store.state.visibleBanks.isEmpty)
        #expect(store.state.visibleSounds.count == 2)
    }

    @Test func theOldFavoritesComeToTheLibrary() async {
        let store = store()
        store.dependencies.ampClient.presetName = { _, _ in "A preset" }
        @Shared(.favoriteSounds) var old: [Int: Sound] = [:]
        $old.withLock { $0 = [5: guitar(gain: 33)] }
        await store.send(.favoriteTapped(.preset(slots[5])))

        await store.send(.ampFound(.guitar))
        #expect(store.state.visibleSounds.map { $0.sound[AmpPanel.gain] } == [33])
        #expect(store.state.visibleSounds.first?.isFavorite == true)
        #expect(store.state.isFavorite(.preset(slots[5])))
    }
}

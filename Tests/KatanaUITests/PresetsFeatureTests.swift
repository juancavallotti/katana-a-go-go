import ComposableArchitecture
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

        await store.send(.presetTapped(slots[4])) {
            $0.loading = slots[4]
        }
        #expect(store.state.selected == slots[4])

        await store.receive(.loadFinished(slots[4])) {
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

        await store.send(.presetTapped(slots[1])) { $0.loading = slots[1] }
        await store.send(.presetTapped(slots[2])) { $0.loading = slots[2] }
        await store.receive(.loadFinished(slots[2])) {
            $0.current = slots[2]
            $0.loading = nil
        }
    }

    @Test func oldNewsDuringALoadAreIgnored() async {

        var state = PresetsFeature.State()
        state.current = slots[0]
        state.loading = slots[3]
        let store = TestStore(initialState: state) { PresetsFeature() }

        await store.send(.ampIsOn(slots[0]))
        #expect(store.state.selected == slots[3])
    }

    @Test func aFailedLoadGoesBackToWhereTheAmpIs() async {

        var state = PresetsFeature.State()
        state.current = slots[0]
        let store = TestStore(initialState: state) { PresetsFeature() } withDependencies: {
            $0.ampClient.loadPreset = { throw KatanaError.presetDidNotLoad($0) }
            $0.ampClient.currentSlot = { PresetSlot.all[0] }
        }

        await store.send(.presetTapped(slots[2])) { $0.loading = slots[2] }
        await store.receive(.loadFailed("The amp didn't switch to 1-C.")) {
            $0.loading = nil
            $0.problem = "The amp didn't switch to 1-C."
        }
        await store.receive(.ampIsOn(slots[0]))
    }

    @Test func nextJumpsBetweenFavoritesWhenFiltered() async {

        var state = PresetsFeature.State()
        state.current = slots[9]
        state.showsOnlyFavorites = true
        state.$favorites.withLock { $0 = [2, 9] }

        let store = TestStore(initialState: state) { PresetsFeature() } withDependencies: {
            $0.ampClient.loadPreset = { _ in }
        }

        //9 is the last favorite so it wraps around.
        await store.send(.nextTapped) { $0.loading = slots[2] }
        await store.receive(.loadFinished(slots[2])) {
            $0.current = slots[2]
            $0.loading = nil
        }
    }

    @Test func favoritesToggle() async {

        let store = TestStore(initialState: PresetsFeature.State()) { PresetsFeature() }

        await store.send(.favoriteTapped(slots[5])) { $0.$favorites.withLock { $0 = [5] } }
        await store.send(.favoriteTapped(slots[5])) { $0.$favorites.withLock { $0 = [] } }
    }

    @Test func aFavoriteComesBackWithItsSound() async {

        var kept = Sound()
        kept[SignalChain.chain] = 8
        let played = LockIsolated<[Sound]>([])

        let store = TestStore(initialState: PresetsFeature.State()) { PresetsFeature() } withDependencies: {
            $0.ampClient.loadPreset = { _ in }
            $0.ampClient.play = { sound in played.withValue { $0.append(sound) } }
        }
        store.exhaustivity = .off

        await store.send(.soundKept(slots[5], kept))
        #expect(store.state.isFavorite(slots[5]))
        await store.send(.presetTapped(slots[5]))
        await store.receive(.loadFinished(slots[5]))
        #expect(played.value == [kept])

        //without the star it's the preset as the amp has it, but the sound waits in case the tap was a mistake.
        await store.send(.favoriteTapped(slots[5]))
        await store.send(.reloadTapped)
        await store.receive(.loadFinished(slots[5]))
        #expect(played.value == [kept])

        await store.send(.favoriteTapped(slots[5]))
        #expect(store.state.favoriteSound(of: slots[5]) == kept)
    }

    /// The favorites from before we kept the sound only have the star.
    @Test func anOldFavoriteLoadsThePreset() async {

        var state = PresetsFeature.State()
        state.$favorites.withLock { $0 = [3] }
        let store = TestStore(initialState: state) { PresetsFeature() } withDependencies: {
            //play is not faked, so the test fails if somebody uses it.
            $0.ampClient.loadPreset = { _ in }
        }

        await store.send(.presetTapped(slots[3])) { $0.loading = slots[3] }
        await store.receive(.loadFinished(slots[3])) {
            $0.current = slots[3]
            $0.loading = nil
        }
    }
}

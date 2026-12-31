import ComposableArchitecture
import KatanaCore
import Testing
@testable import KatanaUI

@MainActor
struct SoundFeatureTests {

    func ready(_ sound: Sound = Sound()) -> SoundFeature.State {
        SoundFeature.State(sound: sound, original: sound)
    }

    @Test func movingAKnobTellsTheAmp() async {

        let sent = LockIsolated<[Int]>([])
        let clock = TestClock()
        let store = TestStore(initialState: ready()) { SoundFeature() } withDependencies: {
            $0.ampClient.setParameter = { parameter, value in
                #expect(parameter == AmpPanel.gain)
                sent.withValue { $0.append(value) }
            }
            $0.ampClient.value = { _ in 60 }
            $0.continuousClock = clock
        }

        await store.send(.changed(AmpPanel.gain, 60)) {
            $0.sound?[AmpPanel.gain] = 60
            $0.moving = [AmpPanel.gain]
        }
        #expect(store.state.isEdited)

        //staying in the same place is not a change.
        await store.send(.changed(AmpPanel.gain, 60))
        await clock.advance(by: .seconds(1))
        await store.receive(.settled(AmpPanel.gain, ampHas: 60)) { $0.moving = [] }
        #expect(sent.value == [60])
    }

    /// An answer that was on its way when we moved the knob has the old value, and the knob can't jump back.
    @Test func aKnobInMotionDoesntJump() async {

        let clock = TestClock()
        let store = TestStore(initialState: ready()) { SoundFeature() } withDependencies: {
            $0.ampClient.setParameter = { _, _ in }
            $0.ampClient.value = { _ in 62 }
            $0.continuousClock = clock
        }
        store.exhaustivity = .off

        await store.send(.changed(AmpPanel.gain, 60))
        await clock.advance(by: .milliseconds(700))
        await store.send(.changed(AmpPanel.gain, 62))
        await clock.advance(by: .milliseconds(700))

        //the rest of the same answer still counts.
        await store.send(.ampChanged(AmpPanel.gain.address, [10, 35]))
        #expect(store.state.sound?[AmpPanel.gain] == 62)
        #expect(store.state.sound?[AmpPanel.volume] == 35)

        await clock.advance(by: .milliseconds(300))
        await store.receive(.settled(AmpPanel.gain, ampHas: 62))
        await store.send(.ampChanged(AmpPanel.gain.address, [10]))
        #expect(store.state.sound?[AmpPanel.gain] == 10)
    }

    @Test func tellsWhenTheAmpDoesntKeepAChange() async {

        let clock = TestClock()
        let store = TestStore(initialState: ready()) { SoundFeature() } withDependencies: {
            $0.ampClient.setParameter = { _, _ in }
            $0.ampClient.value = { _ in 5 }
            $0.continuousClock = clock
        }
        store.exhaustivity = .off

        await store.send(.changed(AmpPanel.gain, 60))
        await clock.advance(by: .seconds(1))
        await store.receive(.settled(AmpPanel.gain, ampHas: 5)) {
            $0.sound?[AmpPanel.gain] = 5
            $0.isChangeLost = true
        }
        await clock.advance(by: .seconds(6))
        await store.receive(.lostChangeRead) { $0.isChangeLost = false }
    }

    /// Without an amp there's nothing to adjust, so the dialog can't stay open.
    @Test func aPedalOpensAndClosesByItselfWhenTheAmpLeaves() async {

        let store = TestStore(initialState: ready()) { SoundFeature() }

        await store.send(.pedalOpened(.fx)) { $0.openPedal = .fx }
        await store.send(.pedalClosed) { $0.openPedal = nil }
        await store.send(.pedalOpened(.reverb)) { $0.openPedal = .reverb }
        await store.send(.ampLeft) { $0 = SoundFeature.State() }
    }

    @Test func knobsWaitWhileTheSoundIsBeingRead() async {

        var state = ready()
        state.isReading = true
        let store = TestStore(initialState: state) { SoundFeature() }

        await store.send(.changed(AmpPanel.gain, 60))
    }

    @Test func followsTheKnobsOnTheAmp() async {

        let store = TestStore(initialState: ready()) { SoundFeature() }
        await store.send(.ampChanged(AmpPanel.volume.address, [35])) { $0.sound?[AmpPanel.volume] = 35 }
    }

    @Test func aFailedReadDoesntShowOldKnobs() async {

        let store = TestStore(initialState: ready()) { SoundFeature() } withDependencies: {
            $0.ampClient.activeSound = { throw KatanaError.disconnected }
        }

        await store.send(.read) { $0.isReading = true }
        await store.receive(.readFailed("The amp got disconnected.")) {
            $0 = SoundFeature.State(problem: "The amp got disconnected.")
        }
    }
}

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
        let store = TestStore(initialState: ready()) { SoundFeature() } withDependencies: {
            $0.ampClient.setParameter = { parameter, value in
                #expect(parameter == AmpPanel.gain)
                sent.withValue { $0.append(value) }
            }
        }

        await store.send(.changed(AmpPanel.gain, 60)) { $0.sound?[AmpPanel.gain] = 60 }
        #expect(store.state.isEdited)

        //staying in the same place is not a change.
        await store.send(.changed(AmpPanel.gain, 60))
        await store.finish()
        #expect(sent.value == [60])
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

import ComposableArchitecture
import Foundation
import KatanaAudio
import KatanaCore
import Testing
@testable import KatanaUI

@MainActor
struct TunerFeatureTests {

    @Test func showsTheNoteAndGoesQuiet() async {

        let store = TestStore(initialState: TunerFeature.State(source: .hardware)) { TunerFeature() } withDependencies: {
            $0.tunerClient.pitches = { _ in
                AsyncStream { continuation in
                    continuation.yield(41.2)
                    continuation.yield(nil)
                    continuation.finish()
                }
            }
        }

        await store.send(.started)
        await store.receive(.heard(41.2)) { $0.frequency = 41.2 }
        await store.receive(.heard(nil)) { $0.frequency = nil }
    }

    @Test func saysWhyItCantHear() async {

        let store = TestStore(initialState: TunerFeature.State(source: .hardware)) { TunerFeature() } withDependencies: {
            $0.tunerClient.pitches = { _ in throw AmpAudioInput.Failure.notAllowed }
        }

        let problem = AmpAudioInput.Failure.notAllowed.localizedDescription
        await store.send(.started)
        await store.receive(.failed(problem)) { $0.problem = problem }
    }

    /// The amp goes along with the tuner on the screen, but only if we are allowed to touch it.
    @Test(arguments: [true, false]) func theAmpGoesToTunerModeAndBack(isUnlocked: Bool) async {

        let sent = LockIsolated<[Bool]>([])
        //both cases run at the same time, so each one gets its own settings.
        let settings = UserDefaults.inMemory
        let state = withDependencies { $0.defaultAppStorage = settings } operation: {
            AppFeature.State(connection: .connected(ampName: "Katana"), source: .hardware)
        }
        state.$isUnlocked.withLock { $0 = isUnlocked }

        let store = TestStore(initialState: state) { AppFeature() } withDependencies: {
            $0.defaultAppStorage = settings
            $0.ampClient.setTunerMode = { isOn in sent.withValue { $0.append(isOn) } }
        }
        store.exhaustivity = .off

        await store.send(.tunerTapped)
        while isUnlocked && sent.value.isEmpty { await Task.yield() }
        await store.send(.tuner(.dismiss))
        await store.finish()

        #expect(store.state.tuner == nil)
        #expect(sent.value == (isUnlocked ? [true, false] : []))
    }

    /// If it stays open we would keep listening to an amp that's gone.
    @Test func closesWhenTheAmpLeaves() async {

        let store = TestStore(initialState: AppFeature.State(connection: .connected(ampName: "Katana"), source: .simulated(.bass))) {
            AppFeature()
        } withDependencies: {
            $0.ampClient.setTunerMode = { _ in }
        }
        store.exhaustivity = .off

        await store.send(.tunerTapped)
        #expect(store.state.tuner != nil)
        await store.send(.ampLeft)
        #expect(store.state.tuner == nil)
    }
}

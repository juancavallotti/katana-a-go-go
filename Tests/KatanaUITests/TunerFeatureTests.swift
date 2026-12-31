import ComposableArchitecture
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

    /// If it stays open we would keep listening to an amp that's gone.
    @Test func closesWhenTheAmpLeaves() async {

        let store = TestStore(initialState: AppFeature.State(connection: .connected(ampName: "Katana"), source: .simulated(.bass))) {
            AppFeature()
        }
        store.exhaustivity = .off

        await store.send(.tunerTapped)
        #expect(store.state.tuner != nil)
        await store.send(.ampLeft)
        #expect(store.state.tuner == nil)
    }
}

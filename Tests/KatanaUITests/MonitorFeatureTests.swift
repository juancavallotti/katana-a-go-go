import ComposableArchitecture
import Foundation
import KatanaAudio
import Testing
@testable import KatanaUI

@MainActor
struct MonitorFeatureTests {

    private func store(
        listen: @escaping @Sendable (AmpClient.Source, Double) async throws -> AsyncThrowingStream<Double, Error>,
        setVolume: @escaping @Sendable (Double) -> Void = { _ in }
    ) -> TestStoreOf<MonitorFeature> {

        let settings = UserDefaults.inMemory
        let state = withDependencies { $0.defaultAppStorage = settings } operation: { MonitorFeature.State() }
        return TestStore(initialState: state) { MonitorFeature() } withDependencies: {
            $0.defaultAppStorage = settings
            $0.monitorClient.listen = listen
            $0.monitorClient.setVolume = setVolume
        }
    }

    /// Nobody asked for it yet, so the first thing we want to see is that it's off.
    @Test func startsOffAndTurnsOnAndOff() async {

        let stopped = LockIsolated(false)
        let store = store(listen: { _, _ in
            AsyncThrowingStream { continuation in
                continuation.onTermination = { _ in stopped.setValue(true) }
                continuation.yield(0.012)
            }
        })
        #expect(!store.state.isOn)

        await store.send(.turnedOn(.hardware)) { $0.isOn = true }
        await store.receive(.started(delay: 0.012)) { $0.delay = 0.012 }
        await store.send(.turnedOff) { $0.isOn = false }
        await store.finish()
        #expect(stopped.value, "the speakers should go quiet when it's turned off")
    }

    @Test func remembersTheVolumeAndStaysInRange() async {

        let sent = LockIsolated<[Double]>([])
        let store = store(
            listen: { _, _ in .finished() },
            setVolume: { volume in sent.withValue { $0.append(volume) } }
        )

        await store.send(.volumeChanged(0.8)) { $0.$volume.withLock { $0 = 0.8 } }
        await store.send(.volumeChanged(3)) { $0.$volume.withLock { $0 = 1 } }
        #expect(sent.value == [0.8, 1])
    }

    @Test func saysWhyItCantPlay() async {

        let store = store(listen: { _, _ in throw AmpMonitor.Failure.notFound })
        let problem = AmpMonitor.Failure.notFound.localizedDescription

        await store.send(.turnedOn(.hardware)) { $0.isOn = true }
        await store.receive(.failed(problem)) {
            $0.isOn = false
            $0.problem = problem
        }
    }

    /// The amp leaves every time we change between guitar and bass. The speakers stay quiet when it comes back.
    @Test func turnsOffWhenTheAmpLeaves() async {

        var state = AppFeature.State(connection: .connected(ampName: "Katana"), source: .simulated(.bass))
        state.monitor.isOn = true
        let store = TestStore(initialState: state) { AppFeature() }
        store.exhaustivity = .off

        await store.send(.ampLeft)
        #expect(!store.state.monitor.isOn)
    }
}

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
            $0.continuousClock = TestClock()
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

    /// With a phone connected the amp ignores us, and it has to work by itself as soon as the phone leaves.
    @Test func insistsUntilTheAmpTunes() async {

        let clock = TestClock()
        let sent = LockIsolated<[Bool]>([])
        let store = TestStore(initialState: AppFeature.State(connection: .connected(ampName: "Katana"), source: .simulated(.bass))) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.ampClient.setTunerMode = { isOn in sent.withValue { $0.append(isOn) } }
        }
        store.exhaustivity = .off

        await store.send(.tunerTapped)
        await clock.advance(by: .seconds(4))
        #expect(sent.value == [true, true, true])

        await store.send(.received(.data(address: AmpMemoryMap.tunerReading, bytes: [0, 1, 3, 8, 8, 1])))
        await store.receive(\.tuner.presented.ampHeard)
        await clock.advance(by: .seconds(10))
        #expect(sent.value == [true, true, true])

        await store.send(.tuner(.dismiss))
        await store.finish()
        #expect(sent.value == [true, true, true, false])
    }

    /// When the amp says what it hears we believe the amp and not our own ears.
    @Test func showsTheReadingOfTheAmp() async {

        let store = TestStore(initialState: AppFeature.State(connection: .connected(ampName: "Katana"), source: .simulated(.bass))) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.ampClient.setTunerMode = { _ in }
        }
        store.exhaustivity = .off

        let lowE = RolandMessage.data(address: AmpMemoryMap.tunerReading, bytes: [0x1C, 1, 2, 9, 2, 1])
        let quiet = RolandMessage.data(address: AmpMemoryMap.tunerReading, bytes: [0, 1, 3, 8, 8, 1])

        await store.send(.tunerTapped)
        await store.send(.tuner(.presented(.heard(440))))
        #expect(store.state.tuner?.note?.name == "A")

        await store.send(.received(lowE))
        await store.receive(\.tuner.presented.ampHeard)
        #expect(store.state.tuner?.note?.name == "E")

        await store.send(.received(quiet))
        await store.receive(\.tuner.presented.ampHeard)
        #expect(store.state.tuner?.note == nil)

        await store.send(.tuner(.dismiss))
        await store.send(.received(lowE))
        await store.finish()
    }

    /// If it stays open we would keep listening to an amp that's gone.
    @Test func closesWhenTheAmpLeaves() async {

        let store = TestStore(initialState: AppFeature.State(connection: .connected(ampName: "Katana"), source: .simulated(.bass))) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = TestClock()
            $0.ampClient.setTunerMode = { _ in }
        }
        store.exhaustivity = .off

        await store.send(.tunerTapped)
        #expect(store.state.tuner != nil)
        await store.send(.ampLeft)
        #expect(store.state.tuner == nil)
    }
}

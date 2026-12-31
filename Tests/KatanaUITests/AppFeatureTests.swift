import ComposableArchitecture
import KatanaCore
import KatanaMIDI
import Testing
@testable import KatanaUI

@MainActor
struct AppFeatureTests {

    /// The whole thing with nothing faked but the amp: connect, read the names and switch.
    @Test func worksFromEndToEndWithTheSimulatedAmp() async {

        let store = TestStore(initialState: AppFeature.State()) { AppFeature() } withDependencies: {
            $0.ampClient = .liveValue
        }
        //here we care about where we end up, the other tests look at the steps.
        store.exhaustivity = .off
        store.timeout = .seconds(5)

        await store.send(.connectTapped(.simulated))
        await store.receive(.connected(ampName: "Simulated Katana"))

        let last = PresetSlot.all[29]
        await store.receive(.presets(.nameRead(last, SimulatedAmp.samplePresetNames[29])))
        #expect(store.state.presets.current == PresetSlot.all[0])
        #expect(store.state.presets.presets.allSatisfy { $0.name != nil })

        await store.send(.presets(.presetTapped(last)))
        await store.receive(.presets(.loadFinished(last)))
        #expect(store.state.presets.current == last)

        //the knobs have to show the new preset, and going back throws away what we moved.
        await store.receive(\.sound.soundRead)
        #expect(store.state.sound.sound?.name == SimulatedAmp.samplePresetNames[29])
        let gain = store.state.sound.sound?[AmpPanel.gain]

        await store.send(.sound(.changed(AmpPanel.gain, 3)))
        #expect(store.state.sound.isEdited)
        await store.send(.presets(.reloadTapped))
        await store.receive(\.sound.soundRead)
        #expect(store.state.sound.sound?[AmpPanel.gain] == gain)

        await store.send(.disconnectTapped)
        await store.finish()
        #expect(store.state.connection == .disconnected(reason: nil))
    }

    @Test func explainsWhenThereIsNoAmp() async {

        let store = TestStore(initialState: AppFeature.State()) { AppFeature() } withDependencies: {
            $0.ampClient.connect = { _ in throw CoreMIDITransport.Failure.ampNotFound }
        }

        await store.send(.connectTapped(.hardware)) { $0.connection = .connecting }
        await store.receive(.presets(.ampLeft))
        await store.receive(.sound(.ampLeft))
        await store.receive(.connectionFailed(CoreMIDITransport.Failure.ampNotFound.localizedDescription)) {
            $0.connection = .disconnected(reason: "I can't find the Katana. Is it on and plugged in, or paired over Bluetooth?")
        }
    }

    @Test func followsThePresetButtonsOnTheAmp() async {

        let store = TestStore(initialState: AppFeature.State()) { AppFeature() }

        await store.send(.received(.data(address: AmpMemoryMap.currentMemory, bytes: [6])))
        await store.receive(.presets(.ampIsOn(PresetSlot.all[6]))) {
            $0.presets.current = PresetSlot.all[6]
        }
    }
}

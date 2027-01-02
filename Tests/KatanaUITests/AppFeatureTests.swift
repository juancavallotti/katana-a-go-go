import ComposableArchitecture
import Foundation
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
            //this one never moves, so nobody looks again in the middle of the test.
            $0.continuousClock = TestClock()
        }
        //here we care about where we end up, the other tests look at the steps.
        store.exhaustivity = .off
        store.timeout = .seconds(5)

        await store.send(.connectTapped(.simulated(.guitar)))
        await store.receive(.connected(ampName: "Simulated Katana"))

        let last = PresetSlot.all[29]
        await store.receive(.presets(.nameRead(last, SimulatedAmp.samplePresetNames[29])))
        #expect(store.state.presets.current == PresetSlot.all[0])
        #expect(store.state.presets.presets.allSatisfy { $0.name != nil })

        await store.send(.presets(.tapped(.preset(last))))
        await store.receive(.presets(.loadFinished(.preset(last))))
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

    /// Between the tap and the new sound the knobs are about the old one, moving them would be a surprise.
    @Test func theKnobsWaitForTheNewPreset() async {

        let (loaded, finishLoading) = AsyncStream<Void>.makeStream()
        var state = AppFeature.State(connection: .connected(ampName: "Katana"), source: .simulated(.guitar))
        state.presets.mode = .guitar
        state.presets.current = PresetSlot.all[0]
        state.sound.sound = Sound()
        state.sound.original = Sound()

        let store = TestStore(initialState: state) { AppFeature() } withDependencies: {
            //setParameter is not faked, so the test fails if a knob gets through.
            $0.ampClient.loadPreset = { _ in for await _ in loaded { return } }
            $0.ampClient.activeSound = { Sound() }
        }
        store.exhaustivity = .off

        await store.send(.presets(.tapped(.preset(PresetSlot.all[1]))))
        await store.receive(.sound(.presetIsChanging))
        #expect(store.state.sound.isReading)

        await store.send(.sound(.changed(AmpPanel.gain, 60)))
        #expect(store.state.sound.sound?[AmpPanel.gain] == 0)

        finishLoading.yield()
        await store.receive(\.sound.soundRead)
        #expect(!store.state.sound.isReading)

        //tapping the one that's playing goes nowhere, so there's nothing to wait for.
        await store.send(.presets(.tapped(.preset(PresetSlot.all[1]))))
        #expect(!store.state.sound.isReading)
    }

    /// Save a sound with another chain, leave, come back, and it should be like we left it. And the preset it came from
    /// has to stay like the amp has it.
    @Test func ourSoundsKeepTheChain() async {

        let store = TestStore(initialState: AppFeature.State()) { AppFeature() } withDependencies: {
            $0.ampClient = .liveValue
            $0.continuousClock = TestClock()
            $0.uuid = .incrementing
        }
        store.exhaustivity = .off
        store.timeout = .seconds(5)
        let slots = PresetSlot.all

        await store.send(.connectTapped(.simulated(.bass)))
        await store.receive(.presets(.nameRead(slots[29], "Bass C-10")))

        await store.send(.sound(.changed(SignalChain.chain, 8)))
        #expect(store.state.sound.isEdited)
        await store.send(.presets(.saved(name: "Other chain", store.state.sound.sound!)))
        #expect(!store.state.sound.isEdited)

        await store.send(.presets(.tapped(.preset(slots[0]))))
        await store.receive(\.sound.soundRead)
        #expect(store.state.sound.sound?[SignalChain.chain] == 7)

        await store.send(.presets(.tapped(.mine(UUID(0)))))
        await store.receive(\.sound.soundRead)
        #expect(store.state.sound.sound?[SignalChain.chain] == 8)
        #expect(store.state.presets.problem == nil)
        #expect(store.state.presets.selectedName == "Other chain")

        //we still hear it, but now it's not saved anywhere.
        await store.send(.presets(.deleted(UUID(0))))
        await store.receive(.presets(.playingSoundDeleted))
        #expect(store.state.sound.isEdited)

        await store.send(.disconnectTapped)
        await store.finish()
    }

    @Test func explainsWhenThereIsNoAmp() async {

        let store = TestStore(initialState: AppFeature.State()) { AppFeature() } withDependencies: {
            $0.continuousClock = TestClock()
            $0.ampClient.isPluggedIn = { false }
            $0.ampClient.disconnect = {}
            $0.ampClient.connect = { _, _ in throw CoreMIDITransport.Failure.ampNotFound }
        }

        await store.send(.connectTapped(.hardware)) {
            $0.connection = .connecting
            $0.source = .hardware
        }
        await store.receive(.presets(.ampLeft))
        await store.receive(.sound(.ampLeft))
        await store.receive(.connectionFailed(CoreMIDITransport.Failure.ampNotFound.localizedDescription)) {
            $0.connection = .disconnected(reason: "I can't find the Katana. Is it on and plugged in, or paired over Bluetooth?")
        }

        //it keeps waiting for the amp until we tell it not to.
        await store.send(.disconnectTapped) {
            $0.connection = .disconnected(reason: nil)
            $0.source = nil
        }
        await store.receive(.presets(.ampLeft))
        await store.receive(.sound(.ampLeft))
    }

    @Test func followsThePresetButtonsOnTheAmp() async {

        let store = TestStore(initialState: AppFeature.State()) { AppFeature() }

        await store.send(.received(.data(address: AmpMemoryMap.currentMemory, bytes: [6])))
        await store.receive(.presets(.ampIsOn(PresetSlot.all[6]))) {
            $0.presets.current = PresetSlot.all[6]
        }
    }

    @Test func bassModeShowsTheBassPresets() async {

        let store = TestStore(initialState: AppFeature.State()) { AppFeature() } withDependencies: {
            $0.ampClient = .liveValue
            //this one never moves, so nobody looks again in the middle of the test.
            $0.continuousClock = TestClock()
        }
        store.exhaustivity = .off
        store.timeout = .seconds(5)

        await store.send(.connectTapped(.simulated(.bass)))
        await store.receive(.presets(.ampFound(.bass)))
        await store.receive(.presets(.nameRead(PresetSlot.all[29], "Bass C-10")))
        #expect(store.state.sound.sound?.mode == .bass)

        await store.send(.disconnectTapped)
        await store.finish()
    }

    /// Going from guitar to bass is turning the amp off and on, nobody should have to press connect after that.
    @Test func connectsAgainWhenTheAmpComesBack() async {

        let clock = TestClock()
        let isPluggedIn = LockIsolated(false)
        let store = TestStore(initialState: AppFeature.State(connection: .connected(ampName: "KATANA:GO"), source: .hardware)) {
            AppFeature()
        } withDependencies: {
            $0.continuousClock = clock
            $0.ampClient.isPluggedIn = { isPluggedIn.value }
            $0.ampClient.connect = { _, _ in try await Task.never() }
            $0.ampClient.disconnect = {}
        }
        store.exhaustivity = .off

        await store.send(.ampLeft)
        await clock.advance(by: .seconds(5))
        #expect(store.state.connection == .disconnected(reason: "The amp got disconnected."))

        isPluggedIn.setValue(true)
        await clock.advance(by: .seconds(2))
        await store.receive(.connectTapped(.hardware))
        #expect(store.state.connection == .connecting)

        await store.send(.disconnectTapped)
        await store.finish()
    }

    /// The steps have to be there while the amp is off, and leave by themselves when it comes back in the other mode.
    @Test func theModeStepsStayUntilTheAmpComesBackInTheOtherOne() async {

        var guitar = Sound()
        guitar[AmpPanel.type] = AmpPanel.types(for: .guitar)[0].value
        var state = AppFeature.State(connection: .connected(ampName: "KATANA:GO"))
        state.sound.sound = guitar
        state.presets.mode = .guitar

        let store = TestStore(initialState: state) { AppFeature() } withDependencies: {
            $0.ampClient.currentSlot = { nil }
            $0.ampClient.presetName = { _, _ in "A preset" }
        }
        store.exhaustivity = .off

        await store.send(.modeTapped) { $0.leavingMode = .guitar }
        await store.send(.ampLeft)
        #expect(store.state.leavingMode == .guitar)

        //somebody can get lost and come back to where it was.
        await store.send(.presets(.ampFound(.guitar)))
        #expect(store.state.leavingMode == .guitar)

        await store.send(.presets(.ampFound(.bass)))
        #expect(store.state.leavingMode == nil)
        await store.finish()
    }

    @Test func aRealAmpStartsLocked() async {

        let wasLookOnly = LockIsolated<Bool?>(nil)
        let store = TestStore(initialState: AppFeature.State()) { AppFeature() } withDependencies: {
            $0.continuousClock = TestClock()
            $0.defaultAppStorage = .inMemory
            $0.ampClient.connect = { _, lookOnly in
                wasLookOnly.setValue(lookOnly)
                return "KATANA:GO"
            }
            $0.ampClient.messages = { AsyncStream { _ in } }
            $0.ampClient.activeSound = { try await Task.never() }
            $0.ampClient.unlock = {}
            $0.ampClient.disconnect = {}
        }
        store.exhaustivity = .off

        await store.send(.connectTapped(.hardware))
        await store.receive(.connected(ampName: "KATANA:GO"))
        #expect(wasLookOnly.value == true)

        //with the lock on, asking for a preset does nothing. If it tried, the test would fail because loadPreset is not faked.
        await store.send(.presets(.tapped(.preset(PresetSlot.all[3]))))
        #expect(store.state.presets.loading == nil)

        await store.send(.unlockTapped)
        #expect(!store.state.isLookOnly)
        #expect(!store.state.sound.isLookOnly)

        await store.send(.disconnectTapped)
        await store.finish()
    }
}

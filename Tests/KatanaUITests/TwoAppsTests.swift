import ComposableArchitecture
import KatanaCore
import Testing
@testable import KatanaUI

/// The phone over Bluetooth and the computer over USB, both on the same amp. Nothing is faked but the amp and the clock.
@MainActor
struct TwoAppsTests {

    private struct Device {
        let store: TestStoreOf<AppFeature>
        let clock: TestClock<Duration>

        /// Lets the app look at the amp again. The conversation with the amp is real, so it needs a moment too.
        @MainActor func wait(_ what: Comment, until isReady: @MainActor (AppFeature.State) -> Bool) async {
            for _ in 0..<200 {
                await clock.advance(by: .milliseconds(500))
                try? await Task.sleep(for: .milliseconds(10))
                await store.skipReceivedActions(strict: false)
                if isReady(store.state) { return }
            }
            Issue.record("Never happened: \(what)")
        }

        @MainActor var sound: Sound { store.state.sound.sound ?? Sound() }
    }

    private func device(on transport: any AmpTransport) async -> Device {

        let clock = TestClock()
        let store = TestStore(initialState: AppFeature.State()) { AppFeature() } withDependencies: {
            $0.ampClient = .live { _ in transport }
            $0.continuousClock = clock
        }
        store.exhaustivity = .off
        store.timeout = .seconds(5)

        await store.send(.connectTapped(.simulated(.bass)))
        await store.receive(.presets(.nameRead(PresetSlot.all[29], "Bass 10-C")))
        return Device(store: store, clock: clock)
    }

    private func leave(_ devices: Device...) async {
        for device in devices {
            await device.store.send(.disconnectTapped)
            await device.store.finish()
        }
    }

    @Test func eachOneFollowsTheOther() async {

        let amp = SimulatedAmp(mode: .bass)
        let computer = await device(on: amp)
        let phone = await device(on: amp.anotherConnection())

        await phone.store.send(.sound(.changed(AmpPanel.gain, 91)))
        await computer.wait("the computer shows the gain of the phone") { $0.sound.sound?[AmpPanel.gain] == 91 }

        //a pedal and one of the settings inside of it, those are not in the first blocks.
        let isOn = 1 - computer.sound[Pedal.reverb.switchParameter]
        let knob = Pedal.reverb.knobs(in: computer.sound)[0]
        let value = computer.sound[knob] == knob.range.lowerBound ? knob.range.upperBound : knob.range.lowerBound
        await computer.store.send(.sound(.changed(Pedal.reverb.switchParameter, isOn)))
        await computer.store.send(.sound(.changed(knob, value)))
        await phone.wait("the phone shows the reverb of the computer") {
            $0.sound.sound?[Pedal.reverb.switchParameter] == isOn && $0.sound.sound?[knob] == value
        }

        //and nobody put the old values back.
        #expect(phone.sound[AmpPanel.gain] == 91)
        #expect(computer.sound[AmpPanel.gain] == 91)
        await leave(computer, phone)
    }

    @Test func bothFollowTheButtonsOnTheAmp() async {

        let amp = SimulatedAmp(mode: .bass)
        let computer = await device(on: amp)
        let phone = await device(on: amp.anotherConnection())
        let isOn = 1 - phone.sound[Pedal.booster.switchParameter]

        amp.touch(Pedal.booster.switchParameter, isOn)
        await phone.wait("the phone shows the switch") { $0.sound.sound?[Pedal.booster.switchParameter] == isOn }
        await computer.wait("the computer shows the switch") { $0.sound.sound?[Pedal.booster.switchParameter] == isOn }

        //only one of them hears about this one.
        amp.pressPresetButton(PresetSlot.all[7])
        for device in [phone, computer] {
            await device.wait("the new preset") { $0.presets.current == PresetSlot.all[7] && $0.sound.sound?.name == "Bass 3-B" }
        }
        await leave(computer, phone)
    }

    @Test func recoversWhenTheAmpIgnoresIt() async {

        let amp = SimulatedAmp(mode: .bass)
        let computer = await device(on: amp)
        let phone = await device(on: amp.anotherConnection())
        let before = phone.sound[AmpPanel.gain]

        amp.ignoreChanges()
        await phone.store.send(.sound(.changed(AmpPanel.gain, 91)))
        #expect(phone.sound[AmpPanel.gain] == 91)
        await phone.wait("it says that the change is lost") { $0.sound.isChangeLost }
        #expect(phone.sound[AmpPanel.gain] == before)

        amp.ignoreChanges(false)
        await phone.store.send(.sound(.changed(AmpPanel.gain, 91)))
        await computer.wait("the second try got there") { $0.sound.sound?[AmpPanel.gain] == 91 }

        //when one leaves it says goodbye for both, so the other one has to say hello again.
        await leave(phone)
        let hellos = { amp.receivedMessages.filter { $0 == .data(address: AmpMemoryMap.editorMode, bytes: [1]) }.count }
        let count = hellos()
        await computer.wait("hello again") { _ in hellos() > count }
        await leave(computer)
    }
}

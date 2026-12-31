import ComposableArchitecture
import KatanaAgent
import KatanaCore
import Testing
@testable import KatanaUI

@MainActor
struct AgentTests {

    private func store(
        source: AmpClient.Source = .simulated(.bass), unlocked: Bool = true
    ) -> (TestStoreOf<AppFeature>, sent: LockIsolated<[SoundParameter: Int]>) {

        var sound = Sound()
        sound[AmpPanel.type] = 6
        sound[AmpPanel.gain] = 30
        sound[AmpPanel.bass] = 50

        var state = AppFeature.State(connection: .connected(ampName: "Katana"), source: source)
        state.$isUnlocked.withLock { $0 = unlocked }
        state.sound.sound = sound
        state.sound.original = sound
        state.presets.mode = .bass

        let sent = LockIsolated<[SoundParameter: Int]>([:])
        let ret = TestStore(initialState: state) { AppFeature() } withDependencies: {
            $0.ampClient.setParameter = { parameter, value in sent.withValue { $0[parameter] = value } }
            $0.ampClient.value = { parameter in sent.value[parameter] ?? 0 }
            $0.continuousClock = ImmediateClock()
        }
        ret.exhaustivity = .off
        return (ret, sent)
    }

    private func ask(_ request: AgentRequest, _ store: TestStoreOf<AppFeature>) async -> AgentReply? {
        let reply = LockIsolated<AgentReply?>(nil)
        await store.send(.agentAsked(AgentCall(request: request) { answer in reply.setValue(answer) })).finish()
        await store.skipReceivedActions(strict: false)
        return reply.value
    }

    private func gain(_ value: Int) -> AgentRequest {
        .change(summary: "Gain \(value)", [AgentChange(section: "Amp", setting: "Gain", value: .number(Double(value)))])
    }

    /// Two rounds from the agent with the person in the middle. Undoing goes back to before the first one, and what the
    /// person moved stays.
    @Test func everythingIsUndoneInOneStep() async {

        let (store, sent) = store()
        #expect(await ask(gain(60), store)?.isProblem == false)
        #expect(await ask(gain(80), store)?.isProblem == false)
        #expect(store.state.sound.sound?[AmpPanel.gain] == 80)
        #expect(store.state.agentWork?.summary == "Gain 80")

        await store.send(.sound(.changed(AmpPanel.bass, 70))).finish()
        #expect(await ask(.undo, store)?.isProblem == false)

        #expect(store.state.sound.sound?[AmpPanel.gain] == 30)
        #expect(store.state.sound.sound?[AmpPanel.bass] == 70)
        #expect(sent.value == [AmpPanel.gain: 30, AmpPanel.bass: 70])
        #expect(store.state.agentWork == nil)
    }

    @Test func oneBadChangeStopsAllOfThem() async {
        let (store, sent) = store()
        let request = AgentRequest.change(summary: "x", [
            AgentChange(section: "Amp", setting: "Gain", value: 60), AgentChange(section: "Amp", setting: "Fuzz", value: 1),
        ])
        #expect(await ask(request, store)?.isProblem == true)
        #expect(sent.value.isEmpty)
        #expect(store.state.agentWork == nil)
    }

    /// The person decides if the app can change things on a real amp, and an agent is no exception.
    @Test func respectsTheLock() async {
        let (store, sent) = store(source: .hardware, unlocked: false)
        #expect(await ask(.look, store)?.isProblem == false)
        #expect(await ask(gain(60), store)?.isProblem == true)
        #expect(sent.value.isEmpty)
    }

    @Test func forgetsWhenThePresetChanges() async {
        let (store, _) = store()
        _ = await ask(gain(60), store)
        await store.send(.sound(.presetIsChanging))
        #expect(store.state.agentWork == nil)
        #expect(await ask(.look, store)?.isProblem == true)
    }
}

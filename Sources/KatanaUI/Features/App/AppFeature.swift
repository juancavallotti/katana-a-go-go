import ComposableArchitecture
import Foundation
import KatanaCore

/// The root: owns the connection and hands what the amp says to whoever cares.
@Reducer
struct AppFeature {

    enum Connection: Equatable, Sendable {
        case disconnected(reason: String?)
        case connecting
        case connected(ampName: String)
    }

    @ObservableState
    struct State: Equatable {
        var connection = Connection.disconnected(reason: nil)
        /// Where we want to be connected, nil when the user asked to disconnect.
        var source: AmpClient.Source?
        var presets = PresetsFeature.State()
        var sound = SoundFeature.State()
        var monitor = MonitorFeature.State()
        //nil when it's closed.
        @Presents var tuner: TunerFeature.State?
        /// Nil when there's nothing from an AI agent in this sound.
        var agentWork: AgentWork?
        /// Nil if we couldn't open it, then there's only the program.
        var agentURL: String?
        /// Nil if none came since the app is open.
        var agentLastSeen: Date?
        /// While we explain how to change modes, the one the amp had when we started. Nil when nobody asked.
        var leavingMode: InstrumentMode?

        //a real amp starts locked, somebody has to say that it's fine to change things on it.
        @Shared(.appStorage("controlsUnlocked")) var isUnlocked = false

        var isLookOnly: Bool { source == .hardware && !isUnlocked }

        /// Nil until the amp tells us.
        var mode: InstrumentMode? { sound.sound?.mode ?? presets.mode }

        var isConnected: Bool {
            if case .connected = connection { true } else { false }
        }
    }

    enum Action: Equatable {
        case connectTapped(AmpClient.Source)
        case disconnectTapped
        case unlockTapped
        case lockTapped
        case connected(ampName: String)
        case connectionFailed(String)
        case received(RolandMessage)
        case ampLeft
        case presets(PresetsFeature.Action)
        case sound(SoundFeature.Action)
        case monitor(MonitorFeature.Action)
        case appOpened
        case agentURLOpened(String)
        case agentAsked(AgentCall)
        case agentUndoTapped
        case agentKeepTapped
        case modeTapped
        case modeHelpClosed
        case tunerTapped
        case tuner(PresentationAction<TunerFeature.Action>)
    }

    private enum CancelID { case connection, looking, tunerMode }

    @Dependency(\.ampClient) var ampClient
    @Dependency(\.agentClient) var agentClient
    @Dependency(\.continuousClock) var clock
    @Dependency(\.date.now) var now

    var body: some ReducerOf<Self> {
        Scope(state: \.presets, action: \.presets) {
            PresetsFeature()
        }
        Scope(state: \.sound, action: \.sound) {
            SoundFeature()
        }
        Scope(state: \.monitor, action: \.monitor) {
            MonitorFeature()
        }
        Reduce { state, action in
            switch action {
            case .appOpened:
                return .run { send in
                    for await news in try agentClient.news() {
                        switch news {
                        case let .opened(url): await send(.agentURLOpened(url))
                        case let .asked(call): await send(.agentAsked(call))
                        }
                    }
                } catch: { _, _ in
                    //another copy of the app has the agents, and everything else works the same without them.
                }

            case let .agentURLOpened(url):
                state.agentURL = url
                return .none

            case let .agentAsked(call):
                state.agentLastSeen = now
                return answer(call, &state)

            case .agentUndoTapped:
                return undoAgent(&state)

            case .agentKeepTapped:
                state.agentWork = nil
                return .none

            case let .connectTapped(source):
                state.connection = .connecting
                state.source = source
                return .merge(
                    .send(.presets(.ampLeft)),
                    .send(.sound(.ampLeft)),
                    .run { [lookOnly = state.isLookOnly] send in
                        let name = try await ampClient.connect(source, lookOnly)
                        await send(.connected(ampName: name))

                        for await message in await ampClient.messages() {
                            await send(.received(message))
                        }
                        await send(.ampLeft)
                    } catch: { error, send in
                        await send(.connectionFailed(error.localizedDescription))
                    }
                    .cancellable(id: CancelID.connection, cancelInFlight: true)
                )

            case .unlockTapped:
                state.$isUnlocked.withLock { $0 = true }
                state.presets.isLookOnly = false
                state.sound.isLookOnly = false
                return .run { _ in
                    try await ampClient.unlock()
                } catch: { error, send in
                    await send(.connectionFailed(error.localizedDescription))
                }

            case .lockTapped:
                state.$isUnlocked.withLock { $0 = false }
                //a new connection is the simplest way to be sure.
                return state.source.map { .send(.connectTapped($0)) } ?? .none

            case .modeTapped:
                state.leavingMode = state.mode
                return .none

            case .modeHelpClosed:
                state.leavingMode = nil
                return .none

            case let .presets(.ampFound(mode)):
                //it came back in the other one, so the steps did their job.
                if let leaving = state.leavingMode, leaving != mode { state.leavingMode = nil }
                return .none

            case .tunerTapped:
                guard state.isConnected, state.tuner == nil, let source = state.source else { return .none }
                var tuner = TunerFeature.State(source: source)
                tuner.isWaitingForTheAmp = source == .hardware && !state.isLookOnly
                state.tuner = tuner
                return askForTheTuner(state)

            case .tuner(.presented(.ampHeard)):
                return .cancel(id: CancelID.tunerMode)

            case .tuner(.dismiss):
                guard !state.isLookOnly else { return .none }
                return .concatenate(
                    .cancel(id: CancelID.tunerMode),
                    .run { _ in try? await ampClient.setTunerMode(false) }
                )

            case .disconnectTapped:
                state.tuner = nil
                state.monitor.isOn = false
                state.source = nil
                state.connection = .disconnected(reason: nil)
                return .merge(
                    .cancel(id: CancelID.connection),
                    .cancel(id: CancelID.looking),
                    .cancel(id: CancelID.tunerMode),
                    .send(.presets(.ampLeft)),
                    .send(.sound(.ampLeft)),
                    .cancel(id: MonitorFeature.CancelID.listening),
                    .run { _ in await ampClient.disconnect() }
                )

            case let .connected(ampName):
                state.connection = .connected(ampName: ampName)
                //the sound tells us if it's guitar or bass, the presets have to wait for that.
                state.presets.isLookOnly = state.isLookOnly
                state.sound.isLookOnly = state.isLookOnly
                return .merge(.send(.sound(.read)), keepLooking())

            case let .connectionFailed(reason):
                state.connection = .disconnected(reason: reason)
                return .merge(.cancel(id: CancelID.looking), waitForTheAmp(state))

            case let .received(message):
                guard case let .data(address, bytes) = message else { return .none }

                if address == AmpMemoryMap.tunerReading {
                    //the last ones can arrive after we close the tuner.
                    return state.tuner == nil ? .none : .send(.tuner(.presented(.ampHeard(Note(ampReading: bytes)))))
                }

                guard address == AmpMemoryMap.currentMemory, let index = bytes.first else {
                    return .send(.sound(.ampChanged(address, bytes)))
                }

                //somebody pressed a preset button on the amp, or it's the answer to our own question.
                let slot = PresetSlot(index: Int(index))
                let isNews = state.presets.loading == nil && state.presets.current != nil && slot != state.presets.current
                return .merge(
                    .send(.presets(.ampIsOn(slot))),
                    isNews ? .send(.sound(.read)) : .none
                )

            case .ampLeft:
                state.tuner = nil
                //when it comes back it's up to the person, the speakers shouldn't start by themselves.
                state.monitor.isOn = false
                state.connection = .disconnected(reason: "The amp got disconnected.")
                return .merge(.cancel(id: MonitorFeature.CancelID.listening), .send(.presets(.ampLeft)), .send(.sound(.ampLeft)), .cancel(id: CancelID.looking), .cancel(id: CancelID.tunerMode), waitForTheAmp(state))

            case .presets(.loadFinished), .presets(.loadFailed):
                return .send(.sound(.read))

            case .sound(.presetIsChanging), .sound(.ampLeft), .sound(.readFailed):
                //what the agent did is gone with the sound.
                state.agentWork = nil
                return .none

            case let .sound(.soundRead(sound)):
                state.agentWork = nil
                guard state.presets.mode != sound.mode else { return .none }
                return .send(.presets(.ampFound(sound.mode)))

            case .presets(.tapped), .presets(.reloadTapped), .presets(.nextTapped), .presets(.previousTapped):
                //sometimes there's nowhere to go, like tapping the one that's playing.
                return state.presets.loading == nil ? .none : .send(.sound(.presetIsChanging))

            case let .presets(.saved(_, sound)), let .presets(.updated(sound)):
                //from here on this is what the changes are compared to.
                state.sound.original = sound
                return .none

            case .presets(.playingSoundDeleted):
                //we still hear it but it's nowhere else, so it counts as something that's not saved.
                state.sound.original = nil
                return .none

            case .presets, .sound, .monitor, .tuner:
                return .none
            }
        }
        .ifLet(\.$tuner, action: \.tuner) {
            TunerFeature()
        }
    }

    /// Our tuner works from the sound, so if the amp doesn't want to change modes we can tune anyway.
    /// The amp doesn't listen to this one while a phone is connected to it, so we insist until it starts talking.
    private func askForTheTuner(_ state: State) -> Effect<Action> {

        guard !state.isLookOnly else { return .none }
        return .run { _ in
            while true {
                try? await ampClient.setTunerMode(true)
                try await clock.sleep(for: .seconds(2))
            }
        }
        .cancellable(id: CancelID.tunerMode, cancelInFlight: true)
    }

    private func keepLooking() -> Effect<Action> {
        .run { _ in
            while true {
                try await clock.sleep(for: .seconds(1))
                //sometimes the amp is busy and doesn't answer, we'll see next time.
                try? await ampClient.lookAgain()
            }
        }
        .cancellable(id: CancelID.looking, cancelInFlight: true)
    }

    /// Changing between guitar and bass means turning the amp off and on, so it's going to leave often. We keep an
    /// eye on the port and connect again by ourselves.
    private func waitForTheAmp(_ state: State) -> Effect<Action> {

        guard state.source == .hardware else { return .none }

        return .run { send in
            //if it's still there the problem is another one, so first we need to see it gone.
            while ampClient.isPluggedIn() { try await clock.sleep(for: .seconds(1)) }
            while !ampClient.isPluggedIn() { try await clock.sleep(for: .seconds(1)) }

            //the port shows up a bit before the amp is ready to talk.
            try await clock.sleep(for: .seconds(1))
            await send(.connectTapped(.hardware))
        }
        .cancellable(id: CancelID.connection, cancelInFlight: true)
    }
}

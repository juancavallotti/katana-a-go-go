import ComposableArchitecture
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

        var isConnected: Bool {
            if case .connected = connection { true } else { false }
        }
    }

    enum Action: Equatable {
        case connectTapped(AmpClient.Source)
        case disconnectTapped
        case connected(ampName: String)
        case connectionFailed(String)
        case received(RolandMessage)
        case ampLeft
        case presets(PresetsFeature.Action)
        case sound(SoundFeature.Action)
    }

    private enum CancelID { case connection }

    @Dependency(\.ampClient) var ampClient
    @Dependency(\.continuousClock) var clock

    var body: some ReducerOf<Self> {
        Scope(state: \.presets, action: \.presets) {
            PresetsFeature()
        }
        Scope(state: \.sound, action: \.sound) {
            SoundFeature()
        }
        Reduce { state, action in
            switch action {
            case let .connectTapped(source):
                state.connection = .connecting
                state.source = source
                return .merge(
                    .send(.presets(.ampLeft)),
                    .send(.sound(.ampLeft)),
                    .run { send in
                        let name = try await ampClient.connect(source)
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

            case .disconnectTapped:
                state.source = nil
                state.connection = .disconnected(reason: nil)
                return .merge(
                    .cancel(id: CancelID.connection),
                    .send(.presets(.ampLeft)),
                    .send(.sound(.ampLeft)),
                    .run { _ in await ampClient.disconnect() }
                )

            case let .connected(ampName):
                state.connection = .connected(ampName: ampName)
                //the sound tells us if it's guitar or bass, the presets have to wait for that.
                return .send(.sound(.read))

            case let .connectionFailed(reason):
                state.connection = .disconnected(reason: reason)
                return waitForTheAmp(state)

            case let .received(message):
                guard case let .data(address, bytes) = message else { return .none }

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
                state.connection = .disconnected(reason: "The amp got disconnected.")
                return .merge(.send(.presets(.ampLeft)), .send(.sound(.ampLeft)), waitForTheAmp(state))

            case .presets(.loadFinished), .presets(.loadFailed):
                return .send(.sound(.read))

            case let .sound(.soundRead(sound)):
                guard state.presets.mode != sound.mode else { return .none }
                return .send(.presets(.ampFound(sound.mode)))

            case .presets, .sound:
                return .none
            }
        }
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

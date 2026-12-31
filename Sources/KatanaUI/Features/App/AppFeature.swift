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
                state.connection = .disconnected(reason: nil)
                return .merge(
                    .cancel(id: CancelID.connection),
                    .send(.presets(.ampLeft)),
                    .send(.sound(.ampLeft)),
                    .run { _ in await ampClient.disconnect() }
                )

            case let .connected(ampName):
                state.connection = .connected(ampName: ampName)
                return .merge(.send(.sound(.read)), .send(.presets(.ampConnected)))

            case let .connectionFailed(reason):
                state.connection = .disconnected(reason: reason)
                return .none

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
                return .merge(.send(.presets(.ampLeft)), .send(.sound(.ampLeft)))

            case .presets(.loadFinished), .presets(.loadFailed):
                return .send(.sound(.read))

            case .presets, .sound:
                return .none
            }
        }
    }
}

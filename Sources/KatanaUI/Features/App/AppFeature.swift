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
    }

    private enum CancelID { case connection }

    @Dependency(\.ampClient) var ampClient

    var body: some ReducerOf<Self> {
        Scope(state: \.presets, action: \.presets) {
            PresetsFeature()
        }
        Reduce { state, action in
            switch action {
            case let .connectTapped(source):
                state.connection = .connecting
                return .merge(
                    .send(.presets(.ampLeft)),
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
                    .run { _ in await ampClient.disconnect() }
                )

            case let .connected(ampName):
                state.connection = .connected(ampName: ampName)
                return .send(.presets(.ampConnected))

            case let .connectionFailed(reason):
                state.connection = .disconnected(reason: reason)
                return .none

            case let .received(message):
                //somebody pressed a preset button on the amp, or it's the answer to our own question.
                if case let .data(address, bytes) = message, address == AmpMemoryMap.currentMemory, let index = bytes.first {
                    return .send(.presets(.ampIsOn(PresetSlot(index: Int(index)))))
                }
                return .none

            case .ampLeft:
                state.connection = .disconnected(reason: "The amp got disconnected.")
                return .send(.presets(.ampLeft))

            case .presets:
                return .none
            }
        }
    }
}

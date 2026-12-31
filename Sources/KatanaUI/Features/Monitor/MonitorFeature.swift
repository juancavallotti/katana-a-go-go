import ComposableArchitecture
import Foundation
import KatanaAudio

/// Hearing the amp through the speakers of this device. It's always off until somebody asks for it.
@Reducer
struct MonitorFeature {

    @ObservableState
    struct State: Equatable {

        //we remember the volume but not this one, nobody wants the speakers to start by surprise.
        var isOn = false
        //nil while it's starting.
        var delay: Double?
        var problem: String?

        @Shared(.appStorage("monitorLevel")) var volume = AmpMonitor.normalVolume
    }

    enum Action: Equatable {
        case turnedOn(AmpClient.Source)
        case turnedOff
        case volumeChanged(Double)
        case started(delay: Double)
        case failed(String)
        case ended
        case problemRead
    }

    enum CancelID { case listening }

    @Dependency(\.monitorClient) var monitorClient

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case let .turnedOn(source):
                state.isOn = true
                state.delay = nil
                state.problem = nil
                return .run { [volume = state.volume] send in
                    for try await delay in try await monitorClient.listen(source, volume) {
                        await send(.started(delay: delay))
                    }
                    await send(.ended)
                } catch: { error, send in
                    await send(.failed(error.localizedDescription))
                }
                .cancellable(id: CancelID.listening, cancelInFlight: true)

            case .turnedOff:
                state.isOn = false
                return .cancel(id: CancelID.listening)

            case let .volumeChanged(volume):
                state.$volume.withLock { $0 = min(max(volume, 0), 1) }
                monitorClient.setVolume(state.volume)
                return .none

            case let .started(delay):
                state.delay = delay
                return .none

            case let .failed(problem):
                state.isOn = false
                state.problem = problem
                return .none

            case .ended:
                state.isOn = false
                return .none

            case .problemRead:
                state.problem = nil
                return .none
            }
        }
    }
}

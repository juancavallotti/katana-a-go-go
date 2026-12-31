import ComposableArchitecture
import KatanaCore

/// The sound we are hearing: reads it from the amp and changes it while we play.
@Reducer
struct SoundFeature {

    @ObservableState
    struct State: Equatable {

        //nil until we read it.
        var sound: Sound?
        /// How it was when we read it, to know if something moved.
        var original: Sound?
        var isReading = false
        var problem: String?
        var isLookOnly = false
        /// The one we are looking at up close.
        var openPedal: Pedal?

        var isEdited: Bool { sound != original }
    }

    enum Action: Equatable {
        case presetIsChanging
        case read
        case soundRead(Sound)
        case readFailed(String)
        case changed(SoundParameter, Int)
        case ampChanged(AmpAddress, [UInt8])
        case pedalOpened(Pedal)
        case pedalClosed
        case ampLeft
    }

    private enum CancelID { case read }

    @Dependency(\.ampClient) var ampClient

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .presetIsChanging:
                //what we show is about to be old. The knobs wait from here until the new sound is read.
                state.isReading = true
                state.problem = nil
                return .cancel(id: CancelID.read)

            case .read:
                state.isReading = true
                state.problem = nil
                return .run { send in
                    await send(.soundRead(try await ampClient.activeSound()))
                } catch: { error, send in
                    await send(.readFailed(error.localizedDescription))
                }
                //this comes after changing presets, so an older read is about a sound that's gone.
                .cancellable(id: CancelID.read, cancelInFlight: true)

            case let .soundRead(sound):
                state.sound = sound
                state.original = sound
                state.isReading = false
                return .none

            case let .readFailed(problem):
                //the knobs would be lying, better not to show them.
                state = State(problem: problem, isLookOnly: state.isLookOnly)
                return .none

            case let .changed(parameter, value):
                //during a read we don't know what the value was, so nothing moves until it's done.
                guard !state.isLookOnly, !state.isReading, let current = state.sound?[parameter] else { return .none }

                let value = parameter.clamp(value)
                guard value != current else { return .none }

                state.sound?[parameter] = value
                return .run { _ in
                    try await ampClient.setParameter(parameter, value)
                } catch: { _, _ in
                    //the amp left, and the connection is the one telling that story.
                }

            case let .ampChanged(address, bytes):
                //somebody moved a knob on the amp. While reading these are only the answers to our questions.
                guard !state.isReading else { return .none }
                state.sound?.apply(bytes, at: address)
                return .none

            case let .pedalOpened(pedal):
                state.openPedal = pedal
                return .none

            case .pedalClosed:
                state.openPedal = nil
                return .none

            case .ampLeft:
                state = State()
                return .cancel(id: CancelID.read)
            }
        }
    }
}

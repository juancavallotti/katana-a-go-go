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
        /// What we just changed. Until the amp has it, what it tells us about these is old news.
        var moving: Set<SoundParameter> = []
        /// The amp ended up with something else than what we asked for.
        var isChangeLost = false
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
        case settled(SoundParameter, ampHas: Int?)
        case lostChangeRead
        case ampChanged(AmpAddress, [UInt8])
        case pedalOpened(Pedal)
        case pedalClosed
        case ampLeft
    }

    private enum CancelID: Hashable { case read, lostChange, settling(SoundParameter) }

    @Dependency(\.ampClient) var ampClient
    @Dependency(\.continuousClock) var clock

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .presetIsChanging:
                //what we show is about to be old. The knobs wait from here until the new sound is read.
                state.isReading = true
                state.problem = nil
                return .merge(.cancel(id: CancelID.read), forgetChanges(&state))

            case .read:
                state.isReading = true
                state.problem = nil
                return .merge(
                    forgetChanges(&state),
                    .run { send in
                        await send(.soundRead(try await ampClient.activeSound()))
                    } catch: { error, send in
                        await send(.readFailed(error.localizedDescription))
                    }
                    //this comes after changing presets, so an older read is about a sound that's gone.
                    .cancellable(id: CancelID.read, cancelInFlight: true)
                )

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
                state.moving.insert(parameter)
                state.isChangeLost = false
                return .merge(
                    .run { _ in
                        try await ampClient.setParameter(parameter, value)
                    } catch: { _, _ in
                        //the amp left, and the connection is the one telling that story.
                    },
                    //every move starts the wait again, so this only gets to ask when the knob is still.
                    .run { send in
                        try await clock.sleep(for: .seconds(1))
                        await send(.settled(parameter, ampHas: try await ampClient.value(parameter)))
                    } catch: { _, send in
                        await send(.settled(parameter, ampHas: nil))
                    }
                    .cancellable(id: CancelID.settling(parameter), cancelInFlight: true)
                )

            case let .settled(parameter, ampHas: value):
                state.moving.remove(parameter)
                guard let value, value != state.sound?[parameter] else { return .none }

                //we don't insist. Maybe the amp ignored us, but maybe another app changed it after us and that one wins.
                state.sound?[parameter] = value
                state.isChangeLost = true
                return .run { send in
                    try await clock.sleep(for: .seconds(6))
                    await send(.lostChangeRead)
                }
                .cancellable(id: CancelID.lostChange, cancelInFlight: true)

            case .lostChangeRead:
                state.isChangeLost = false
                return .none

            case let .ampChanged(address, bytes):
                //somebody moved a knob on the amp, or in another app. While reading these are only the answers to our questions.
                guard !state.isReading, let current = state.sound else { return .none }

                var sound = current
                sound.apply(bytes, at: address)
                for parameter in state.moving { sound[parameter] = current[parameter] }

                //most of the time it's what we already have, and then there's nothing to draw again.
                if sound != current { state.sound = sound }
                return .none

            case let .pedalOpened(pedal):
                state.openPedal = pedal
                return .none

            case .pedalClosed:
                state.openPedal = nil
                return .none

            case .ampLeft:
                let forgetting = forgetChanges(&state)
                state = State()
                return .merge(.cancel(id: CancelID.read), forgetting)
            }
        }
    }

    /// They were about a sound that's leaving.
    private func forgetChanges(_ state: inout State) -> Effect<Action> {
        let ids = state.moving.map(CancelID.settling)
        state.moving = []
        state.isChangeLost = false
        return .merge(ids.map { .cancel(id: $0) } + [.cancel(id: CancelID.lostChange)])
    }
}

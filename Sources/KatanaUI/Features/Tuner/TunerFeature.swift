import ComposableArchitecture
import Foundation
import KatanaCore

@Reducer
struct TunerFeature {

    @ObservableState
    struct State: Equatable {

        let source: AmpClient.Source

        //nil when it's quiet.
        var frequency: Double?
        var problem: String?

        //the amp has a tuner too. When it talks to us we show that one, so both screens say the same.
        var isAmpTuning = false
        var ampNote: Note?
        //we asked for its tuner and it didn't answer yet.
        var isWaitingForTheAmp = false

        @Shared(.appStorage("tunerReference")) var reference = 440

        static let references = 430...450

        var note: Note? {
            isAmpTuning ? ampNote : frequency.flatMap { Note(frequency: $0, reference: Double(reference)) }
        }
    }

    enum Action: Equatable {
        case started
        case heard(Double?)
        case ampHeard(Note?)
        case failed(String)
        case referenceChanged(Int)
    }

    @Dependency(\.tunerClient) var tunerClient

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .started:
                return .run { [source = state.source] send in
                    for await frequency in try await tunerClient.pitches(source) {
                        await send(.heard(frequency))
                    }
                } catch: { error, send in
                    await send(.failed(error.localizedDescription))
                }

            case let .heard(frequency):
                state.frequency = frequency
                return .none

            case let .ampHeard(note):
                state.isAmpTuning = true
                state.isWaitingForTheAmp = false
                state.ampNote = note
                return .none

            case let .failed(problem):
                state.frequency = nil
                state.problem = problem
                return .none

            case let .referenceChanged(reference):
                guard State.references.contains(reference) else { return .none }
                state.$reference.withLock { $0 = reference }
                return .none
            }
        }
    }
}

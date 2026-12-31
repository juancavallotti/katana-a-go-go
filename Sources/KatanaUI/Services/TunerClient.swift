import ComposableArchitecture
import Foundation
import KatanaAudio
import KatanaCore

/// Where the tuner gets the pitch from.
@DependencyClient
struct TunerClient: Sendable {

    /// The frequency of what's being played, nil when it's quiet. The amp stops being heard when the task is cancelled.
    var pitches: @Sendable (AmpClient.Source) async throws -> AsyncStream<Double?>
}

extension TunerClient: DependencyKey {

    static let liveValue = TunerClient(
        pitches: { source in
            switch source {
            case .hardware: try await AmpAudioInput.pitches()
            case let .simulated(mode): simulatedStrings(for: mode)
            }
        }
    )

    /// Somebody tuning each string: starts a bit off and gets there.
    private static func simulatedStrings(for mode: InstrumentMode) -> AsyncStream<Double?> {

        let strings = switch mode {
        case .guitar: [82.41, 110.0, 146.83, 196.0, 246.94, 329.63]
        case .bass: [41.2, 55.0, 73.42, 98.0]
        }

        return AsyncStream { continuation in
            let playing = Task {
                while !Task.isCancelled {
                    for (index, string) in strings.enumerated() {
                        for step in 0..<40 {
                            let cents = (index % 2 == 0 ? -35.0 : 35.0) * max(1 - Double(step) / 25, 0)
                            continuation.yield(string * pow(2, cents / 1200))
                            try await Task.sleep(for: .milliseconds(80))
                        }
                        continuation.yield(nil)
                        try await Task.sleep(for: .milliseconds(600))
                    }
                }
            }
            continuation.onTermination = { _ in playing.cancel() }
        }
    }
}

extension DependencyValues {

    var tunerClient: TunerClient {
        get { self[TunerClient.self] }
        set { self[TunerClient.self] = newValue }
    }
}

import ComposableArchitecture
import Foundation
import KatanaAudio

/// Plays the amp through the speakers of this device.
@DependencyClient
struct MonitorClient: Sendable {

    /// The delay in seconds, every time it changes. It stops playing when the task is cancelled.
    var listen: @Sendable (AmpClient.Source, _ volume: Double) async throws -> AsyncThrowingStream<Double, Error>
    var setVolume: @Sendable (Double) -> Void
}

extension MonitorClient: DependencyKey {

    static let liveValue: MonitorClient = {

        let monitor = AmpMonitor()
        return MonitorClient(
            listen: { source, volume in
                guard case .hardware = source else { throw Silence() }
                monitor.volume = volume
                return try await monitor.start()
            },
            setVolume: { monitor.volume = $0 }
        )
    }()

    private struct Silence: LocalizedError {
        var errorDescription: String? { "The simulated amp doesn't make any sound, this needs the real one." }
    }
}

extension DependencyValues {

    var monitorClient: MonitorClient {
        get { self[MonitorClient.self] }
        set { self[MonitorClient.self] = newValue }
    }
}

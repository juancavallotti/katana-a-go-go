import ComposableArchitecture
import Foundation
import KatanaCore
import KatanaMIDI

/// What the features need from the amp. In TCA this is how the outside world gets in, so the tests can
/// swap any of these for a fake.
@DependencyClient
struct AmpClient: Sendable {

    enum Source: Equatable, Sendable {
        case hardware
        case simulated(InstrumentMode)
    }

    /// Returns the name of the amp we got connected to. If there was another connection, it gets closed first.
    var connect: @Sendable (Source) async throws -> String
    var disconnect: @Sendable () async -> Void
    /// Is there an amp plugged in? This doesn't talk to it.
    var isPluggedIn: @Sendable () -> Bool = { false }
    /// Everything the amp says, it finishes when the amp goes away.
    var messages: @Sendable () async -> AsyncStream<RolandMessage> = { .finished }

    var currentSlot: @Sendable () async throws -> PresetSlot?
    var presetName: @Sendable (PresetSlot, InstrumentMode) async throws -> String
    /// Returns when the amp confirms the change.
    var loadPreset: @Sendable (PresetSlot) async throws -> Void

    /// The sound that's playing right now.
    var activeSound: @Sendable () async throws -> Sound
    /// Changes the sound that's playing, the saved presets are not touched.
    var setParameter: @Sendable (SoundParameter, _ value: Int) async throws -> Void
}

extension AmpClient: DependencyKey {

    static var liveValue: AmpClient {
        let session = AmpSession()
        return AmpClient(
            connect: { try await session.connect(to: $0) },
            disconnect: { await session.disconnect() },
            isPluggedIn: { !MIDIPort.katanas().isEmpty },
            messages: { await session.messages() },
            currentSlot: { try await session.current().currentSlot() },
            presetName: { try await session.current().name(of: $0, in: $1) },
            loadPreset: { try await session.current().load($0) },
            activeSound: { try await session.current().activeSound() },
            setParameter: { try await session.current().set($0, to: $1) }
        )
    }
}

extension DependencyValues {

    var ampClient: AmpClient {
        get { self[AmpClient.self] }
        set { self[AmpClient.self] = newValue }
    }
}

/// Holds the one connection we have at a time.
private actor AmpSession {

    private var client: KatanaClient?

    func connect(to source: AmpClient.Source) async throws -> String {

        await disconnect()

        let transport: any AmpTransport = switch source {
        case .hardware: try CoreMIDITransport.firstKatana()
        case let .simulated(mode): SimulatedAmp(mode: mode)
        }

        let ret = KatanaClient(transport: transport)
        try await ret.connect()
        client = ret
        return ret.ampName
    }

    func disconnect() async {
        let leaving = client
        client = nil
        await leaving?.disconnect()
    }

    func messages() -> AsyncStream<RolandMessage> {
        client?.messages ?? .finished
    }

    func current() throws -> KatanaClient {
        guard let client else { throw KatanaError.disconnected }
        return client
    }
}

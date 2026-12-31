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
    var connect: @Sendable (Source, _ lookOnly: Bool) async throws -> String
    /// Leaves the look only mode.
    var unlock: @Sendable () async throws -> Void
    var disconnect: @Sendable () async -> Void
    /// Is there an amp plugged in? This doesn't talk to it.
    var isPluggedIn: @Sendable () -> Bool = { false }
    /// Everything the amp says, it finishes when the amp goes away.
    var messages: @Sendable () async -> AsyncStream<RolandMessage> = { .finished }

    /// The amp may not tell us when somebody presses its buttons, so we ask. What changed comes through `messages`.
    var lookAgain: @Sendable () async throws -> Void

    var currentSlot: @Sendable () async throws -> PresetSlot?
    var presetName: @Sendable (PresetSlot, InstrumentMode) async throws -> String
    /// Returns when the amp confirms the change.
    var loadPreset: @Sendable (PresetSlot) async throws -> Void

    /// The sound that's playing right now.
    var activeSound: @Sendable () async throws -> Sound
    /// Makes the amp sound like something we kept, on top of the preset that's loaded.
    var play: @Sendable (Sound) async throws -> Void
    /// Changes the sound that's playing, the saved presets are not touched.
    var setParameter: @Sendable (SoundParameter, _ value: Int) async throws -> Void
    /// What the amp has right now, once our own changes got there.
    var value: @Sendable (SoundParameter) async throws -> Int
    /// Puts the amp itself in tuner mode, or takes it out.
    var setTunerMode: @Sendable (Bool) async throws -> Void
}

extension AmpClient: DependencyKey {

    static var liveValue: AmpClient { live { SimulatedAmp(mode: $0) } }

    /// The tests bring their own simulated amp, to have two apps on the same one.
    static func live(simulated: @escaping @Sendable (InstrumentMode) -> any AmpTransport) -> AmpClient {
        let session = AmpSession(simulated: simulated)
        return AmpClient(
            connect: { try await session.connect(to: $0, lookOnly: $1) },
            unlock: { try await session.current().unlock() },
            disconnect: { await session.disconnect() },
            isPluggedIn: { !MIDIPort.katanas().isEmpty },
            messages: { await session.messages() },
            lookAgain: { try await session.current().lookAgain() },
            currentSlot: { try await session.current().currentSlot() },
            presetName: { try await session.current().name(of: $0, in: $1) },
            loadPreset: { try await session.current().load($0) },
            activeSound: { try await session.current().activeSound() },
            play: { try await session.current().play($0) },
            setParameter: { try await session.current().set($0, to: $1) },
            value: { try await session.current().value(of: $0) },
            setTunerMode: { try await session.current().setTunerMode($0) }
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
    private let simulated: @Sendable (InstrumentMode) -> any AmpTransport

    init(simulated: @escaping @Sendable (InstrumentMode) -> any AmpTransport) {
        self.simulated = simulated
    }

    func connect(to source: AmpClient.Source, lookOnly: Bool) async throws -> String {

        await disconnect()

        let transport: any AmpTransport = switch source {
        case .hardware: try CoreMIDITransport.firstKatana()
        case let .simulated(mode): simulated(mode)
        }

        let ret = KatanaClient(transport: transport, lookOnly: lookOnly)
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

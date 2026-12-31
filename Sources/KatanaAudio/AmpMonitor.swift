import AVFoundation
import KatanaCore
import os

/// Plays the sound of the amp through the speakers of the computer, live.
///
/// Usually we will want to `start` it, and keep the stream it gives back for as long as we want to hear the amp.
/// Nothing is recorded, the sound only passes by.
///
/// NOTE: for now this is only for the Mac. An iPhone hears the amp over USB-C as well, but there the system decides
/// where the sound comes out, and we need a real phone to see if it lets us use its own speaker.
public final class AmpMonitor: @unchecked Sendable {

    public enum Failure: LocalizedError, Equatable {

        case notAllowed
        case notFound
        case noSpeakers
        case couldNotStart
        case notHereYet

        public var errorDescription: String? {
            switch self {
            case .notAllowed:
                "I need permission to listen to the amp. You can give it in System Settings, Privacy & Security, Microphone."
            case .notFound:
                "I can't hear the amp. This needs the USB cable, Bluetooth doesn't bring the sound."
            case .noSpeakers:
                "I can't find any speakers other than the amp itself."
            case .couldNotStart:
                "I found the amp but I couldn't play its sound here."
            case .notHereYet:
                "I can only do this on the Mac for now."
            }
        }
    }

    /// From 0 to 1. It can change at any moment, also while it's playing.
    ///
    /// The amp already sends its loud notes close to the maximum, so above `normalVolume` we only win by turning those
    /// down. A bit of that is fine, but with a lot of it everything sounds saturated.
    public var volume: Double {
        get { target.withLock { Double(cbrt($0 / Self.loudest)) } }
        //our ears are not linear, this curve makes the slider feel even from one end to the other.
        set {
            let position = Float(min(max(newValue, 0), 1))
            target.withLock { $0 = Self.loudest * position * position * position }
        }
    }

    /// Where the sound comes out just like the amp sends it.
    public static let normalVolume = 0.63

    //with the slider at the end, these are 12 dB more. The Limiter takes care of the peaks.
    private static let loudest: Float = Float(1 / (normalVolume * normalVolume * normalVolume))

    //what the audio thread multiplies by.
    let target = OSAllocatedUnfairLock(initialState: Float(0))

    public init(volume: Double = AmpMonitor.normalVolume) {
        self.volume = volume
    }

    #if os(macOS)

    /// Gives back how long the sound takes to come out, in seconds, every time it starts or the speakers change.
    /// It ends when the amp leaves, and it stops playing when nobody is reading it.
    public func start() async throws -> AsyncThrowingStream<Double, Error> {

        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw Failure.notAllowed }

        let (ret, continuation) = AsyncThrowingStream<Double, Error>.makeStream()
        let player = MonitorPlayer(gain: target, continuation: continuation)
        continuation.onTermination = { _ in player.stop() }
        player.start()
        return ret
    }

    #else

    public func start() async throws -> AsyncThrowingStream<Double, Error> { throw Failure.notHereYet }

    #endif
}

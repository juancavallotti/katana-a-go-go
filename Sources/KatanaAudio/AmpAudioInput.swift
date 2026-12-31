import AVFoundation
import KatanaCore

/// The sound of the amp, it's a regular USB microphone for the computer.
///
/// We use it for the tuner. The amp has its own, but nobody knows how to ask for what it hears.
/// Nothing is recorded, each piece of audio is gone as soon as we know its pitch.
public final class AmpAudioInput: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {

    public enum Failure: LocalizedError, Equatable {

        case notAllowed
        case notFound
        case couldNotStart

        public var errorDescription: String? {
            switch self {
            case .notAllowed:
                #if os(iOS)
                "I need permission to listen to the amp. You can give it in Settings, Apps, Katana a Go Go."
                #else
                "I need permission to listen to the amp. You can give it in System Settings, Privacy & Security, Microphone."
                #endif
            case .notFound:
                "I can't hear the amp. The tuner needs the USB cable, Bluetooth doesn't bring the sound."
            case .couldNotStart:
                "I found the amp but I couldn't start listening to it."
            }
        }
    }

    private let session = AVCaptureSession()
    private let continuation: AsyncStream<Double?>.Continuation

    //everything that touches the session or the tracker happens here.
    private let queue = DispatchQueue(label: "tuner")
    private var tracker: PitchTracker?
    private var trackerRate = 0.0

    /// The pitch of what's being played, nil when it's quiet. It stops listening when nobody is reading this.
    public static func pitches() async throws -> AsyncStream<Double?> {

        #if os(iOS)
        return try await PhoneTuner.pitches()
        #else
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw Failure.notAllowed }

        let devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
        //never fall back to another one, tuning with the microphone of the laptop would be very confusing.
        guard let amp = devices.first(where: { $0.localizedName.localizedCaseInsensitiveContains("katana") }) else {
            throw Failure.notFound
        }

        let (ret, continuation) = AsyncStream<Double?>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let input = try AmpAudioInput(device: amp, continuation: continuation)
        continuation.onTermination = { _ in input.stop() }
        input.start()
        return ret
        #endif
    }

    private init(device: AVCaptureDevice, continuation: AsyncStream<Double?>.Continuation) throws {

        self.continuation = continuation
        super.init()

        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureAudioDataOutput()
        guard session.canAddInput(input), session.canAddOutput(output) else { throw Failure.couldNotStart }

        session.addInput(input)
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
    }

    private func start() {
        queue.async { self.session.startRunning() }
    }

    private func stop() {
        queue.async { self.session.stopRunning() }
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {

        guard let (samples, rate) = Self.samples(of: buffer) else { return }

        if tracker == nil || trackerRate != rate {
            tracker = PitchTracker(sampleRate: rate)
            trackerRate = rate
        }
        tracker?.hear(samples).forEach { continuation.yield($0) }
    }

    /// All the channels together as one.
    private static func samples(of buffer: CMSampleBuffer) -> (samples: [Float], rate: Double)? {

        guard let description = buffer.formatDescription else { return nil }

        let format = AVAudioFormat(cmAudioFormatDescription: description)
        let count = AVAudioFrameCount(buffer.numSamples)
        guard let audio = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { return nil }
        audio.frameLength = count

        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            buffer, at: 0, frameCount: Int32(count), into: audio.mutableAudioBufferList
        )
        guard status == noErr else { return nil }

        //the amp decides the format, so we take any of the usual ones.
        let channels = Int(format.channelCount)
        let read: (_ channel: Int, _ index: Int) -> Float
        if let data = audio.floatChannelData {
            read = { data[$0][$1 * audio.stride] }
        } else if let data = audio.int16ChannelData {
            read = { Float(data[$0][$1 * audio.stride]) / Float(Int16.max) }
        } else if let data = audio.int32ChannelData {
            read = { Float(data[$0][$1 * audio.stride]) / Float(Int32.max) }
        } else {
            return nil
        }

        let ret = (0..<Int(count)).map { index in
            (0..<channels).reduce(Float(0)) { $0 + read($1, index) } / Float(channels)
        }
        return (ret, format.sampleRate)
    }
}

#if os(iOS)
import AVFoundation
import os

/// What `MonitorPlayer` does on the Mac, with the pieces a phone gives us: from the amp to the volume, a limiter so the
/// loud notes don't saturate, and out.
///
/// NOTE: nobody heard this one yet, the simulator has no amp to plug in.
final class PhoneMonitorPlayer: @unchecked Sendable {

    private static let lowestForSmallSpeakers: Float = 90

    private let gain: OSAllocatedUnfairLock<Float>
    private let continuation: AsyncThrowingStream<Double, Error>.Continuation

    //everything happens here, the notifications come from any thread.
    private let queue = DispatchQueue(label: "monitor")

    private var engine: AVAudioEngine?
    private var equalizer: AVAudioUnitEQ?
    private var observers: [any NSObjectProtocol] = []
    private var hasSession = false
    private var route: [String] = []

    init(gain: OSAllocatedUnfairLock<Float>, continuation: AsyncThrowingStream<Double, Error>.Continuation) {
        self.gain = gain
        self.continuation = continuation
    }

    func start() {
        queue.async {
            self.watch()
            self.play()
        }
    }

    func stop() {
        queue.async {
            self.observers.forEach(NotificationCenter.default.removeObserver)
            self.observers = []
            self.hush()
        }
    }

    func volumeChanged() {
        queue.async { self.equalizer?.globalGain = self.decibels }
    }

    private var decibels: Float { max(20 * log10(max(gain.withLock { $0 }, 0.00001)), -96) }

    private func play() {
        do {
            continuation.yield(try connect())
        } catch {
            hush()
            continuation.finish(throwing: error)
        }
    }

    private func connect() throws -> Double {

        hasSession = try PhoneAudioSession.enter()
        guard hasSession else { throw AmpMonitor.Failure.notFound }
        guard try PhoneAudioSession.moveToTheSpeaker() else { throw AmpMonitor.Failure.phoneSaysNo }
        route = Self.currentRoute

        let engine = AVAudioEngine()
        let equalizer = AVAudioUnitEQ(numberOfBands: 1)
        let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0
        ))

        let lowCut = equalizer.bands[0]
        lowCut.filterType = .highPass
        lowCut.frequency = Self.lowestForSmallSpeakers
        lowCut.bypass = !PhoneAudioSession.isOnSmallSpeaker
        equalizer.globalGain = decibels

        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw AmpMonitor.Failure.couldNotStart }
        engine.attach(equalizer)
        engine.attach(limiter)
        engine.connect(engine.inputNode, to: equalizer, format: format)
        engine.connect(equalizer, to: limiter, format: format)
        engine.connect(limiter, to: engine.mainMixerNode, format: format)
        try engine.start()

        self.engine = engine
        self.equalizer = equalizer
        return PhoneAudioSession.delay + limiter.auAudioUnit.latency
    }

    private func hush() {
        engine?.stop()
        engine = nil
        equalizer = nil
        guard hasSession else { return }
        hasSession = false
        PhoneAudioSession.stopUsingTheSpeaker()
        PhoneAudioSession.leave()
    }

    // MARK: - Somebody plugs headphones, unplugs the amp, or calls

    private func watch() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { [weak self] _ in
                self?.queue.async { [weak self] in self?.routeChanged() }
            },
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] note in
                let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
                //the speaker shouldn't start by itself after a call, so this is the end of it.
                self?.queue.async { [weak self] in self?.finish() }
            },
        ]
    }

    private static var currentRoute: [String] {
        let route = AVAudioSession.sharedInstance().currentRoute
        return (route.inputs + route.outputs).map(\.uid)
    }

    private func routeChanged() {

        //we cause some of these ourselves, so first we check that something really changed.
        guard engine != nil, Self.currentRoute != route else { return }
        hush()
        play()
    }

    private func finish() {
        hush()
        continuation.finish(throwing: AmpMonitor.Failure.interrupted)
    }
}
#endif

#if os(macOS)
import CoreAudio
import Foundation
import os

/// The part of the monitor that talks to Core Audio.
///
/// The amp and the speakers each have their own clock, and with time they drift apart. So we ask the system to join
/// them in one private device and to keep them together, that way there's no queue in the middle making it late.
final class MonitorPlayer: @unchecked Sendable {

    /// How many samples travel together. Fewer means less delay, but the computer has to be on time more often.
    private static let bufferSize = 128

    private let gain: OSAllocatedUnfairLock<Float>
    private let continuation: AsyncThrowingStream<Double, Error>.Continuation

    //everything but the sound itself happens here.
    private let queue = DispatchQueue(label: "monitor")

    private var amp: AudioDevice?
    private var speakers: AudioDevice?
    //the rate the speakers had before us, we leave them as we found them.
    private var speakersRate: Double?
    private var joined: AudioDevice?
    private var playing: AudioDeviceIOProcID?
    private var watcher: AudioObjectPropertyListenerBlock?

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
            self.unwatch()
            self.hush()
        }
    }

    private func play() {
        do {
            continuation.yield(try join())
        } catch {
            hush()
            continuation.finish(throwing: error)
        }
    }

    private func join() throws -> Double {

        guard let amp = AudioDevice.amp else { throw AmpMonitor.Failure.notFound }
        guard let speakers = AudioDevice.speakers(besides: amp) else { throw AmpMonitor.Failure.noSpeakers }
        self.amp = amp
        self.speakers = speakers

        //both have to go at the same speed, and the amp is the picky one.
        if speakers.rate != amp.rate {
            speakersRate = speakers.rate
            speakers.rate = amp.rate
        }

        //the speakers go first, down there we count on this order.
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Katana monitor",
            kAudioAggregateDeviceUIDKey: "katana-monitor-\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: 1,
            kAudioAggregateDeviceMainSubDeviceKey: speakers.uid,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: speakers.uid],
                [kAudioSubDeviceUIDKey: amp.uid, kAudioSubDeviceDriftCompensationKey: 1],
            ],
        ]
        var id = AudioObjectID(kAudioObjectUnknown)
        guard AudioHardwareCreateAggregateDevice(description as CFDictionary, &id) == noErr else {
            throw AmpMonitor.Failure.couldNotStart
        }
        let joined = AudioDevice(id: id)
        self.joined = joined
        joined.bufferSize = Self.bufferSize

        //headphones can bring their own microphone, and that's not what we want to hear.
        let sound = Self.sound(
            gain: gain, skippingInputs: speakers.streams(.input).count, outputs: speakers.streams(.output).count
        )
        guard AudioDeviceCreateIOProcIDWithBlock(&playing, id, nil, sound) == noErr,
              AudioDeviceStart(id, playing) == noErr
        else { throw AmpMonitor.Failure.couldNotStart }

        let samples = amp.delay(.input) + speakers.delay(.output) + 2 * joined.bufferSize
        return Double(samples) / amp.rate
    }

    /// The audio thread runs this one hundreds of times per second: no waiting and no asking for memory in here.
    static func sound(
        gain: OSAllocatedUnfairLock<Float>, skippingInputs: Int, outputs: Int
    ) -> AudioDeviceIOBlock {

        //it starts from silence, so it comes in without a click.
        nonisolated(unsafe) var current: Float = 0
        nonisolated(unsafe) var target: Float = 0

        return { _, input, _, output, _ in

            let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            let all = UnsafeMutableAudioBufferListPointer(output)

            //the amp has speakers too, and it must not hear itself.
            for buffer in all { memset(buffer.mData, 0, Int(buffer.mDataByteSize)) }

            guard inputs.count > skippingInputs, let source = inputs[skippingInputs].mData else { return }
            let sourceChannels = Int(inputs[skippingInputs].mNumberChannels)
            let sourceFrames = Int(inputs[skippingInputs].mDataByteSize) / 4 / max(sourceChannels, 1)
            let samples = source.assumingMemoryBound(to: Float.self)

            //if somebody is moving the slider right now, we'll see it the next time.
            if let new = gain.withLockIfAvailable({ $0 }) { target = new }
            let first = current

            //some speakers have a stream for both sides, and others one for each.
            var channel = 0
            for index in 0..<min(outputs, all.count) {
                guard let data = all[index].mData else { continue }
                let channels = Int(all[index].mNumberChannels)
                let frames = min(sourceFrames, Int(all[index].mDataByteSize) / 4 / max(channels, 1))
                let destination = data.assumingMemoryBound(to: Float.self)

                //only left and right, a big interface can have many more.
                for side in 0..<min(channels, max(2 - channel, 0)) {
                    let from = min(channel + side, sourceChannels - 1)
                    let step = (target - first) / Float(max(frames, 1))
                    for frame in 0..<frames {
                        //a loud note should not become noise, so we cut it before the speakers do.
                        let value = samples[frame * sourceChannels + from] * (first + step * Float(frame + 1))
                        destination[frame * channels + side] = min(max(value, -1), 1)
                    }
                }
                channel += channels
            }
            current = target
        }
    }

    private func hush() {
        if let joined {
            if let playing {
                AudioDeviceStop(joined.id, playing)
                AudioDeviceDestroyIOProcID(joined.id, playing)
            }
            AudioHardwareDestroyAggregateDevice(joined.id)
        }
        if let speakersRate { speakers?.rate = speakersRate }
        playing = nil
        joined = nil
        speakersRate = nil
        speakers = nil
        amp = nil
    }

    /// Somebody plugs headphones, or unplugs the amp.
    private func watch() {

        let watcher: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.devicesChanged() }
        self.watcher = watcher
        for var address in Self.watched {
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, watcher)
        }
    }

    private func unwatch() {
        guard let watcher else { return }
        for var address in Self.watched {
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, watcher)
        }
        self.watcher = nil
    }

    private static let watched = [
        AudioObjectPropertyAddress(kAudioHardwarePropertyDevices),
        AudioObjectPropertyAddress(kAudioHardwarePropertyDefaultOutputDevice),
    ]

    private func devicesChanged() {

        //our own joined device shows up here too, so first we check that something really changed.
        guard joined != nil else { return }
        guard let amp = AudioDevice.amp else {
            hush()
            continuation.finish()
            return
        }
        guard amp != self.amp || AudioDevice.speakers(besides: amp) != speakers else { return }
        hush()
        play()
    }
}
#endif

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

        let ceiling = Self.ceiling, recovery = Self.recovery, patience = Self.patience

        //it starts from silence, so it comes in without a click.
        nonisolated(unsafe) var current: Float = 0
        nonisolated(unsafe) var target: Float = 0
        //how loud the last notes were, it falls little by little.
        nonisolated(unsafe) var peak: Float = 0
        nonisolated(unsafe) var waited = 0

        return { _, input, _, output, _ in

            let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            let all = UnsafeMutableAudioBufferListPointer(output)

            //the amp has speakers too, and it must not hear itself.
            for buffer in all { memset(buffer.mData, 0, Int(buffer.mDataByteSize)) }

            guard inputs.count > skippingInputs,
                  let ampLeft = Side(inputs[skippingInputs], channel: 0)
            else { return }
            let ampRight = Side(inputs[skippingInputs], channel: 1) ?? ampLeft

            //some speakers have a stream for both sides, and others one for each. A big interface can have many more,
            //but we only want left and right.
            var left: Side?, right: Side?
            for index in 0..<min(outputs, all.count) {
                for channel in 0..<Int(all[index].mNumberChannels) where right == nil {
                    if left == nil { left = Side(all[index], channel: channel) } else { right = Side(all[index], channel: channel) }
                }
            }
            guard let left else { return }

            //if somebody is moving the slider right now, we'll see it the next time.
            if let new = gain.withLockIfAvailable({ $0 }) { target = new }

            let frames = min(ampLeft.frames, left.frames, right?.frames ?? .max)
            let step = (target - current) / Float(max(frames, 1))
            for frame in 0..<frames {

                let volume = current + step * Float(frame + 1)
                let one = ampLeft[frame] * volume, other = ampRight[frame] * volume

                //a loud note turns everything down at once and then it comes back slowly, cutting it would sound harsh.
                let loud = max(abs(one), abs(other))
                if loud >= peak { peak = loud; waited = 0 } else if waited < patience { waited += 1 } else { peak = max(loud, peak * recovery) }
                let limit = peak > ceiling ? ceiling / peak : 1
                left[frame] = one * limit
                right?[frame] = other * limit
            }
            current = target
        }
    }

    //a bit under the maximum, so nothing breaks up on the way out.
    static let ceiling: Float = 0.95
    //the lowest string of a bass takes some 16 ms from one peak to the next. If the volume moves in between it bends the
    //wave, and that sounds like distortion, so we wait a bit longer than that. These are samples at 48 kHz.
    private static let patience = 960
    //and then it takes around half a second to come back.
    private static let recovery: Float = 0.99996

    /// One channel of a stream, where left and right come mixed one after the other.
    private struct Side {

        let frames: Int
        private let data: UnsafeMutablePointer<Float>
        private let stride: Int

        init?(_ buffer: AudioBuffer, channel: Int) {
            guard let data = buffer.mData, channel < buffer.mNumberChannels else { return nil }
            self.data = data.assumingMemoryBound(to: Float.self) + channel
            stride = Int(buffer.mNumberChannels)
            frames = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / stride
        }

        subscript(frame: Int) -> Float {
            get { data[frame * stride] }
            nonmutating set { data[frame * stride] = newValue }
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

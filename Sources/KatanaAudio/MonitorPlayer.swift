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

    //a bass still sounds like a bass without these, our ears fill in the low note from the ones above it.
    //only for the speakers inside of the computer, headphones and big speakers get everything.
    private static let lowestForSmallSpeakers = 90.0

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
            gain: gain, skippingInputs: speakers.streams(.input).count, outputs: speakers.streams(.output).count,
            lowCut: speakers.isInternalSpeaker ? LowCut(below: Self.lowestForSmallSpeakers, rate: amp.rate) : nil
        )
        guard AudioDeviceCreateIOProcIDWithBlock(&playing, id, nil, sound) == noErr,
              AudioDeviceStart(id, playing) == noErr
        else { throw AmpMonitor.Failure.couldNotStart }

        let samples = amp.delay(.input) + speakers.delay(.output) + 2 * joined.bufferSize + Limiter.delay
        return Double(samples) / amp.rate
    }

    /// The audio thread runs this one hundreds of times per second: no waiting and no asking for memory in here.
    static func sound(
        gain: OSAllocatedUnfairLock<Float>, skippingInputs: Int, outputs: Int, lowCut: LowCut? = nil
    ) -> AudioDeviceIOBlock {

        //it starts from silence, so it comes in without a click.
        nonisolated(unsafe) var current: Float = 0
        nonisolated(unsafe) var target: Float = 0
        nonisolated(unsafe) let limiter = Limiter()
        nonisolated(unsafe) var leftCut = lowCut, rightCut = lowCut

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
                var one = ampLeft[frame] * volume, other = ampRight[frame] * volume
                if let cut = leftCut?.process(one) { one = cut }
                if let cut = rightCut?.process(other) { other = cut }

                let ret = limiter.process(one, other)
                left[frame] = ret.left
                right?[frame] = ret.right
            }
            current = target
        }
    }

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

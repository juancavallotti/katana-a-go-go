#if os(iOS)
import AVFoundation
import os

/// On a phone the system decides where the sound comes from and where it goes, we can only ask and then check.
///
/// The tuner and the speaker can both be using it, so it's released when the last one leaves.
enum PhoneAudioSession {

    private static let users = OSAllocatedUnfairLock(initialState: 0)

    private static var session: AVAudioSession { .sharedInstance() }

    /// Never another microphone: through the speaker it would howl, and the tuner would hear the room.
    static func isAmp(_ port: AVAudioSessionPortDescription) -> Bool {
        port.portName.localizedCaseInsensitiveContains("katana")
    }

    static var hearsTheAmp: Bool { session.currentRoute.inputs.contains(where: isAmp) }

    static var playsOnTheAmp: Bool { session.currentRoute.outputs.contains(where: isAmp) }

    /// In seconds, what the phone itself says that it takes.
    static var delay: Double { session.inputLatency + session.outputLatency + session.ioBufferDuration * 2 }

    /// Only the small speaker of the phone can't play the lows.
    static var isOnSmallSpeaker: Bool { session.currentRoute.outputs.contains { $0.portType == .builtInSpeaker } }

    static var isAllowed: Bool {
        get async { await AVAudioApplication.requestRecordPermission() }
    }

    /// Nil when there's no cable. The phone only tells us what's plugged in once it knows that we want to record.
    static func findTheAmp() throws -> AVAudioSessionPortDescription? {
        try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothA2DP])
        return session.availableInputs?.first(where: isAmp)
    }

    /// Leaves the phone listening to the amp, or gives back false when the amp isn't there. Each true needs a `leave()`.
    static func enter() throws -> Bool {

        guard let amp = try findTheAmp() else { return false }
        try session.setPreferredInput(amp)
        //these two are only wishes, the phone may give us something else.
        try? session.setPreferredSampleRate(48_000)
        try? session.setPreferredIOBufferDuration(128 / 48_000)
        try session.setActive(true)
        guard hearsTheAmp else {
            if users.withLock({ $0 }) == 0 { try? session.setActive(false, options: .notifyOthersOnDeactivation) }
            return false
        }

        users.withLock { $0 += 1 }
        return true
    }

    static func leave() {
        let isLast = users.withLock { count in
            count -= 1
            return count == 0
        }
        guard isLast else { return }
        try? session.setPreferredInput(nil)
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// The amp has speakers too, so the phone likes to send the sound back there. Headphones are fine as they are.
    ///
    /// NOTE: Apple says that asking for the speaker brings the microphone of the phone with it. So we ask for the amp
    /// again, and look at what we got. If the phone doesn't want to, nothing plays. We need a real phone to know.
    static func moveToTheSpeaker() throws -> Bool {
        guard playsOnTheAmp else { return hearsTheAmp }
        try session.overrideOutputAudioPort(.speaker)
        if !hearsTheAmp, let amp = session.availableInputs?.first(where: isAmp) { try session.setPreferredInput(amp) }
        return hearsTheAmp && !playsOnTheAmp
    }

    static func stopUsingTheSpeaker() { try? session.overrideOutputAudioPort(.none) }
}
#endif

import CoreMIDI
import Foundation
import Observation

/// Keeps the list of ports alive while the app is running.
///
/// Core MIDI tells the news only through the run loop of the thread that opened the first client. If that's a background
/// thread nobody hears them: the list stays as it was when the app started, a Katana that we pair later never shows up,
/// and one that leaves never goes away. So the first client is this one, and it's opened on the main thread.
@MainActor
public enum MIDIWatcher {

    private static var client = MIDIClientRef()
    private static let news = News()

    @Observable @MainActor
    fileprivate final class News { var seesAKatana = false }

    /// The views that read this one update by themselves.
    public static var seesAKatana: Bool { news.seesAKatana }

    /// Call it before anything else touches Core MIDI. More than once is fine.
    public static func start() {
        guard client == 0 else { return }
        let status = MIDIClientCreateWithBlock("Katana a Go Go ports" as CFString, &client) { _ in
            Task { @MainActor in look() }
        }
        if status != noErr { client = 0 }
        look()
    }

    #if os(macOS)
    private static let attempts = "KATANA_MIDI_ATTEMPTS"

    /// The MIDI service of macOS leaves a few seconds after the last app that used it. If we open right in that moment
    /// we get connected to one that's already going away, and from there this process never sees a device again: not with
    /// a new client, not even with MIDIRestart. What works is another process, so the app starts itself over.
    ///
    /// Call it before there's any window, that way nobody notices.
    public static func startOrBeginAgain() {

        start()
        let attempt = ProcessInfo.processInfo.environment[attempts].flatMap(Int.init) ?? 0
        guard client == 0, attempt < 5, let program = Bundle.main.executablePath else {
            unsetenv(attempts)
            return
        }

        setenv(attempts, "\(attempt + 1)", 1)
        Thread.sleep(forTimeInterval: 0.5)
        //this one only comes back when it fails, and then the app opens without MIDI and says so.
        execv(program, CommandLine.unsafeArgv)
    }
    #endif

    private static func look() {
        news.seesAKatana = !MIDIPort.katanas().isEmpty
    }
}

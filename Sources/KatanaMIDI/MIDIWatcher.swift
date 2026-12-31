import CoreMIDI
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
        MIDIClientCreateWithBlock("Katana a Go Go ports" as CFString, &client) { _ in
            Task { @MainActor in look() }
        }
        look()
    }

    private static func look() {
        news.seesAKatana = !MIDIPort.katanas().isEmpty
    }
}

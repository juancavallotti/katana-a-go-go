import KatanaCore
import KatanaUI
import SwiftUI

@main
struct KatanaPhoneApp: App {

    /// --simulated or --simulated-bass, same as on the Mac.
    private var simulatedMode: InstrumentMode? {
        let arguments = CommandLine.arguments
        if arguments.contains("--simulated-bass") { return .bass }
        return arguments.contains("--simulated") ? .guitar : nil
    }

    var body: some Scene {
        WindowGroup {
            KatanaPhoneView(simulated: simulatedMode)
        }
    }
}

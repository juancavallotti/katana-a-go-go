import CoreAudioKit
import KatanaCore
import KatanaUI
import SwiftUI

@main
struct KatanaApp: App {

    //macOS brings its own window to pair midi devices, so we don't have to build one.
    @State private var bluetoothWindow = CABTLEMIDIWindowController()

    private let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Katana"

    /// --simulated or --simulated-bass
    private var simulatedMode: InstrumentMode? {
        let arguments = CommandLine.arguments
        if arguments.contains("--simulated-bass") { return .bass }
        return arguments.contains("--simulated") ? .guitar : nil
    }

    var body: some Scene {
        Window(name, id: "main") {
            KatanaRootView(simulated: simulatedMode)
                .frame(minWidth: 1240, minHeight: 700)
        }
        .defaultSize(width: 1440, height: 940)
        .commands {
            CommandMenu("Amp") {
                Button("Pair over Bluetooth...") { bluetoothWindow.showWindow(nil) }
            }
        }
    }
}

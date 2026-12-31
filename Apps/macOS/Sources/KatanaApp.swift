import CoreAudioKit
import KatanaUI
import SwiftUI

@main
struct KatanaApp: App {

    //macOS brings its own window to pair midi devices, so we don't have to build one.
    @State private var bluetoothWindow = CABTLEMIDIWindowController()

    var body: some Scene {
        Window("Katana a Go Go", id: "main") {
            KatanaRootView(simulated: CommandLine.arguments.contains("--simulated"))
                .frame(minWidth: 760, minHeight: 480)
        }
        .commands {
            CommandMenu("Amp") {
                Button("Pair over Bluetooth...") { bluetoothWindow.showWindow(nil) }
            }
        }
    }
}

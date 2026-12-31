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
                .frame(minWidth: 1180, minHeight: 700)
        }
        .defaultSize(width: 1360, height: 820)
        .commands {
            CommandMenu("Amp") {
                Button("Pair over Bluetooth...") { bluetoothWindow.showWindow(nil) }
            }
        }
    }
}

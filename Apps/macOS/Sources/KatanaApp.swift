import CoreAudioKit
import KatanaCore
import KatanaUI
import SwiftUI

@main
enum Launch {

    static func main() {
        KatanaRootView.prepare()
        KatanaApp.main()
    }
}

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

    /// The window of macOS is fine, we only need it to say loud and clear that BOSS has nothing to do with this.
    private func showAbout() {

        let centered = NSMutableParagraphStyle()
        centered.alignment = .center

        let ret = NSMutableAttributedString(
            string: "This is not an official app.\n",
            attributes: [.font: NSFont.boldSystemFont(ofSize: 13)]
        )
        ret.append(NSAttributedString(
            string: """
                It's not made, endorsed or supported by BOSS or Roland. \
                BOSS and KATANA belong to their owners.

                Free and open source, under the MIT license.

                """,
            attributes: [.font: NSFont.systemFont(ofSize: 11)]
        ))
        ret.append(NSAttributedString(
            string: "github.com/juancavallotti/katana-a-go-go",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .link: "https://github.com/juancavallotti/katana-a-go-go",
            ]
        ))
        let everything = NSRange(location: 0, length: ret.length)
        ret.addAttribute(.paragraphStyle, value: centered, range: everything)
        //without a color it comes out black, and we can't read it in dark mode.
        ret.addAttribute(.foregroundColor, value: NSColor.labelColor, range: everything)

        NSApp.orderFrontStandardAboutPanel(options: [.credits: ret])
        NSApp.activate()
    }

    /// The program inside of the app that the agents start.
    private var agentTool: String { Bundle.main.bundleURL.appending(path: "Contents/MacOS/katana-mcp").path(percentEncoded: false) }

    private func showAgentHelp() {

        let alert = NSAlert()
        alert.messageText = "Let an AI agent help with your sound"
        alert.informativeText = """
            It can see the sound that's playing, change it while it explains what it does, and undo everything in one step. \
            Your saved presets are never touched.

            For Claude Code, copy the command and run it in a terminal, once. Any other agent that speaks MCP can use the \
            program itself. Then keep this app open, and ask for the sound you want.
            """
        alert.addButton(withTitle: "Copy the Claude Code command")
        alert.addButton(withTitle: "Copy the path of the program")
        alert.addButton(withTitle: "Cancel")

        let copied: String? = switch alert.runModal() {
        case .alertFirstButtonReturn: "claude mcp add --scope user katana -- \"\(agentTool)\""
        case .alertSecondButtonReturn: agentTool
        default: nil
        }
        guard let copied else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(copied, forType: .string)
    }

    var body: some Scene {
        Window(name, id: "main") {
            KatanaRootView(simulated: simulatedMode)
                .frame(minWidth: 1240, minHeight: 700)
        }
        .defaultSize(width: 1440, height: 940)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About \(name)") { showAbout() }
            }
            CommandMenu("Amp") {
                Button("Pair over Bluetooth...") { bluetoothWindow.showWindow(nil) }
                Button("Connect an AI Agent...") { showAgentHelp() }
            }
        }
    }
}

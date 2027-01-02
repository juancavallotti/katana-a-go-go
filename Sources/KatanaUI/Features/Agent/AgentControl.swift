#if os(macOS)
import ComposableArchitecture
import SwiftUI

/// Goes in the toolbar: how to bring an AI agent, and if one is already here.
struct AgentControl: View {

    let store: StoreOf<AppFeature>

    @State private var isOpen = false

    var body: some View {
        Button("AI Agent", systemImage: "wand.and.sparkles") { isOpen.toggle() }
            .labelStyle(.titleAndIcon)
            .help("Let an AI agent help with your sound")
            .popover(isPresented: $isOpen, arrowEdge: .bottom) {
                AgentHelp(url: store.agentURL, lastSeen: store.agentLastSeen, isLookOnly: store.isLookOnly)
            }
            .focusedSceneValue(\.agentHelp, $isOpen)
    }
}

/// The same thing from the menu of the app.
public struct AgentMenuItem: View {

    @FocusedValue(\.agentHelp) private var isOpen

    public init() {}

    public var body: some View {
        Button("Connect an AI Agent...") { isOpen?.wrappedValue = true }
            .disabled(isOpen == nil)
    }
}

extension FocusedValues {
    @Entry var agentHelp: Binding<Bool>?
}

private struct AgentHelp: View {

    let url: String?
    let lastSeen: Date?
    let isLookOnly: Bool

    @State private var copied: String?

    /// The program inside of the app that the agents start.
    private let tool = Bundle.main.bundleURL.appending(path: "Contents/MacOS/katana-mcp").path(percentEncoded: false)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Let an AI agent help with your sound")
                .font(.headline)
            status
            Text("It can change what's playing while it explains what it does, and you undo all of it in one step. It also finds, loads and saves sounds. The presets on the amp are never touched.")

            if let url {
                copyable("The URL of the MCP server. It only works on this Mac, and whoever has it can use your amp, so keep it to yourself.", url)
                copyable("For Claude Code, run this once in a terminal:", "claude mcp add --transport http --scope user katana \(url)")
                DisclosureGroup("My agent doesn't take a URL") { copyable("It can start this program instead:", tool) }
            } else {
                Text("The URL is not available, maybe another copy of the app is open.")
                copyable("For Claude Code, run this once in a terminal:", "claude mcp add --scope user katana -- \"\(tool)\"")
                copyable("Other agents can start this program:", tool)
            }

            Text("Then keep this app open, and ask for the sound you want.")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(width: 420)
    }

    @ViewBuilder private var status: some View {
        VStack(alignment: .leading, spacing: 6) {
            //each request comes and goes, so we know when one was here but not if it's going to come back.
            if let lastSeen {
                Label { Text("It works, an agent was here \(lastSeen, style: .relative) ago.") } icon: { Image(systemName: "checkmark.circle.fill") }
            } else {
                Label("No agent has come since you opened the app.", systemImage: "circle.dashed")
            }
            if isLookOnly {
                Label("The controls are locked, so for now it can only look.", systemImage: "lock.fill")
            }
        }
        .foregroundStyle(.secondary)
    }

    private func copyable(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            HStack(alignment: .top) {
                Text(text)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(copied == text ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    copied = text
                }
            }
            .padding(10)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        }
    }
}
#endif

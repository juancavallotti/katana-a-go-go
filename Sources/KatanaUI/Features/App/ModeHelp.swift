import ComposableArchitecture
import KatanaCore
import SwiftUI

extension View {

    /// The steps to change modes. They go over the whole app because the amp leaves in the first one, and everything that
    /// shows it leaves too.
    func modeHelp(_ store: StoreOf<AppFeature>) -> some View {
        sheet(item: Binding(
            get: { store.leavingMode },
            set: { if $0 == nil { store.send(.modeHelpClosed) } }
        )) {
            ModeHelp(current: $0, isConnected: store.isConnected) { store.send(.modeHelpClosed) }
        }
    }
}

extension InstrumentMode: Identifiable {
    public var id: Self { self }
}

/// The amp has no command to change modes, it's only done with its buttons and they are a bit cryptic.
private struct ModeHelp: View {

    let current: InstrumentMode
    let isConnected: Bool
    let close: () -> Void

    private var other: InstrumentMode { current == .guitar ? .bass : .guitar }

    private var steps: [String] {
        [
            "Turn the amp off.",
            "Hold its Bluetooth button while you turn it on.",
            "Press + or – on the amp until it says \(other.rawValue.uppercased()).",
            "Push that same button in to choose it. The amp says TURN OFF THE POWER.",
            "Turn the amp off and on one more time.",
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Change to \(other.rawValue) mode")
                .font(.title2.bold())
            Text("This is done on the amp, the app can't do it for you. Each mode has its own presets, and yours stay where they are.")
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: "\(index + 1).circle.fill")
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Step \(index + 1)")
                        Text(step)
                    }
                }
            }
            .font(.body.weight(.medium))

            HStack(spacing: 8) {
                if !isConnected { ProgressView().controlSize(.small) }
                Text(isConnected ? "I'll connect again by myself when it's done." : "Waiting for the amp...")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Close", action: close)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(maxWidth: 460)
        .presentationDetents([.medium, .large])
    }
}

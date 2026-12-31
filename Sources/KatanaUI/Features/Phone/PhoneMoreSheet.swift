#if os(iOS)
import ComposableArchitecture
import CoreAudioKit
import KatanaCore
import SwiftUI

/// Everything that's not needed while playing: the speaker, the lock, the connection and who made this.
struct PhoneMoreSheet: View {

    let store: StoreOf<AppFeature>

    @Environment(\.dismiss) private var dismiss
    @State private var isAskingToUnlock = false

    private var monitor: StoreOf<MonitorFeature> { store.scope(state: \.monitor, action: \.monitor) }

    var body: some View {
        NavigationStack {
            Form {
                if store.isConnected { speaker }
                if store.source == .hardware { lock }
                connection
                Section("About") { UnofficialNotice() }
            }
            .navigationTitle("Katana a Go Go")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                        .tint(.gray)
                }
            }
        }
        .tint(.gray)
    }

    private var speaker: some View {
        Section {
            Toggle("Hear the amp here", isOn: Binding(
                get: { monitor.isOn },
                set: { isOn in
                    if isOn, let source = store.source { monitor.send(.turnedOn(source)) } else { monitor.send(.turnedOff) }
                }
            ))
            if monitor.isOn {
                Slider(value: Binding(get: { monitor.volume }, set: { monitor.send(.volumeChanged($0)) }), in: 0...1) {
                    Text("Volume")
                } minimumValueLabel: {
                    Image(systemName: "speaker.fill")
                } maximumValueLabel: {
                    Image(systemName: "speaker.wave.3.fill")
                }
            }
            if let problem = monitor.problem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.subheadline)
            }
        } header: {
            Text("Sound")
        } footer: {
            Text(speakerNote)
        }
    }

    private var speakerNote: String {
        guard monitor.isOn else { return "Through the speaker of the iPhone or your headphones. It needs the USB-C cable, Bluetooth doesn't bring the sound." }
        return monitor.delay.map { "It arrives about \(Int(($0 * 1000).rounded())) ms after you play." } ?? "Starting..."
    }

    private var lock: some View {
        Section {
            Toggle("Change things on the amp", isOn: Binding(
                get: { store.isUnlocked },
                set: { isOn in if isOn { isAskingToUnlock = true } else { store.send(.lockTapped) } }
            ))
            .unlockDialog(isPresented: $isAskingToUnlock) { store.send(.unlockTapped) }
        } footer: {
            Text("When it's off the app only looks. Your saved presets are never touched, with this on or off.")
        }
    }

    private var connection: some View {
        Section("Amp") {
            LabeledContent("Connected to", value: ampName)
            Group {
                NavigationLink("Pair over Bluetooth") { BluetoothPairing() }
                Button("Connect to the Katana") { store.send(.connectTapped(.hardware)) }
                Button("Use the simulated bass amp") { store.send(.connectTapped(.simulated(.bass))) }
                Button("Use the simulated guitar amp") { store.send(.connectTapped(.simulated(.guitar))) }
                if store.isConnected {
                    Button("Disconnect") {
                        store.send(.disconnectTapped)
                        dismiss()
                    }
                }
            }
            .foregroundStyle(.white)
        }
    }

    private var ampName: String {
        switch store.connection {
        case let .connected(ampName): ampName
        case .connecting: "Connecting..."
        case .disconnected: "Nothing"
        }
    }
}

/// iOS brings its own screen to pair midi devices, so we don't have to build one.
struct BluetoothPairing: View {

    var body: some View {
        Controller()
            .ignoresSafeArea()
            .navigationTitle("Bluetooth")
            .navigationBarTitleDisplayMode(.inline)
    }

    private struct Controller: UIViewControllerRepresentable {
        func makeUIViewController(context: Context) -> CABTMIDICentralViewController { CABTMIDICentralViewController() }
        func updateUIViewController(_ controller: CABTMIDICentralViewController, context: Context) {}
    }
}

/// Loud and clear: BOSS has nothing to do with this.
struct UnofficialNotice: View {

    var alignment: HorizontalAlignment = .leading

    var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            Text("This is not an official app.").font(.subheadline.weight(.semibold))
            Text("It's not made, endorsed or supported by BOSS or Roland, and it's not affiliated with them. BOSS and KATANA belong to their owners.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
#endif

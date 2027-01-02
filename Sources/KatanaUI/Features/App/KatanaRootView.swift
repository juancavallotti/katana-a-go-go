import ComposableArchitecture
import KatanaCore
import KatanaMIDI
import SwiftUI

/// The whole app. Each platform only needs to put this inside of a window.
public struct KatanaRootView: View {

    @State private var store = Store(initialState: AppFeature.State()) { AppFeature() }

    private let firstSource: AmpClient.Source

    /// Give it a simulated mode to start with the amp that lives in memory, good for working on the app away from the real one.
    public init(simulated mode: InstrumentMode? = nil) {
        firstSource = mode.map { .simulated($0) } ?? .hardware
        MIDIWatcher.start()
    }

    #if os(macOS)
    /// The first thing the app has to do, before it shows anything.
    public static func prepare() { MIDIWatcher.startOrBeginAgain() }
    #endif

    public var body: some View {
        NavigationSplitView {
            PresetListView(store: store.scope(state: \.presets, action: \.presets))
                .navigationSplitViewColumnWidth(min: 240, ideal: 270)
                .disabled(!store.isConnected)
        } detail: {
            detail
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        SaveControl(
                            presets: store.scope(state: \.presets, action: \.presets),
                            sound: store.scope(state: \.sound, action: \.sound)
                        )
                    }
                    #if os(macOS)
                    ToolbarItem(placement: .primaryAction) { AgentControl(store: store) }
                    #endif
                    ToolbarItem(placement: .primaryAction) {
                        MonitorControl(store: store.scope(state: \.monitor, action: \.monitor), source: store.source)
                            .disabled(!store.isConnected)
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("Tuner", systemImage: "tuningfork") { store.send(.tunerTapped) }
                            .labelStyle(.titleAndIcon)
                            .keyboardShortcut("t")
                            .disabled(!store.isConnected)
                    }
                    ConnectionMenu(store: store)
                }
        }
        .sheet(item: $store.scope(state: \.tuner, action: \.tuner)) { TunerView(store: $0) }
        .modeHelp(store)
        .environment(\.skin, Skin(mode: store.mode))
        .task {
            store.send(.appOpened)
            store.send(.connectTapped(firstSource))
        }
    }

    @ViewBuilder private var detail: some View {
        switch store.connection {
        case .connecting:
            ProgressView("Looking for the amp...")
        case let .disconnected(reason):
            ContentUnavailableView {
                Label("No amp", systemImage: "cable.connector.slash")
            } description: {
                Text("\(reason ?? "Plug in the Katana:GO with a USB-C cable.")\nI'll connect as soon as I see it.")
            } actions: {
                Button("Connect now") { store.send(.connectTapped(.hardware)) }
                    .buttonStyle(.borderedProminent)
                Button("Use the simulated amp") { store.send(.connectTapped(.simulated(.guitar))) }
            }
        case .connected:
            RigView(
                presets: store.scope(state: \.presets, action: \.presets),
                sound: store.scope(state: \.sound, action: \.sound),
                onModeTapped: { store.send(.modeTapped) }
            )
            .safeAreaInset(edge: .top, spacing: 0) {
                if store.isLookOnly {
                    LookOnlyBar { store.send(.unlockTapped) }
                } else if let work = store.agentWork {
                    AgentBar(work: work, undo: { store.send(.agentUndoTapped) }, keep: { store.send(.agentKeepTapped) })
                }
            }
        }
    }
}

private struct LookOnlyBar: View {

    let unlock: () -> Void

    @State private var isAsking = false

    var body: some View {
        HStack {
            Label("Look only. The app follows the amp but doesn't change anything on it.", systemImage: "lock.fill")
            Spacer()
            Button("Unlock controls") { isAsking = true }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
        .unlockDialog(isPresented: $isAsking, unlock: unlock)
    }
}

extension View {

    /// What we ask before letting the app change things on a real amp, it's the same on every device.
    func unlockDialog(isPresented: Binding<Bool>, unlock: @escaping () -> Void) -> some View {
        confirmationDialog("Did you back up your presets in Boss Tone Studio?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Yes, unlock") { unlock() }
            Button("Not yet", role: .cancel) {}
        } message: {
            Text("Switching presets and turning knobs doesn't write to your saved presets, but this protocol is not official, so it's better to have a copy.")
        }
    }
}

private struct ConnectionMenu: ToolbarContent {

    let store: StoreOf<AppFeature>

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("Connect to the Katana") { store.send(.connectTapped(.hardware)) }
                Button("Use the simulated guitar amp") { store.send(.connectTapped(.simulated(.guitar))) }
                Button("Use the simulated bass amp") { store.send(.connectTapped(.simulated(.bass))) }
                Divider()
                if store.source == .hardware, store.isUnlocked {
                    Button("Lock the controls") { store.send(.lockTapped) }
                }
                Button("Disconnect") { store.send(.disconnectTapped) }
                    .disabled(!store.isConnected)
            } label: {
                Label(title, systemImage: store.isConnected ? "cable.connector" : "cable.connector.slash")
                    .labelStyle(.titleAndIcon)
            }
        }
    }

    private var title: String {
        switch store.connection {
        case let .connected(ampName): ampName
        case .connecting: "Connecting..."
        case .disconnected: "Not connected"
        }
    }
}

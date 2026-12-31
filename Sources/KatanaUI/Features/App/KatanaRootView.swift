import ComposableArchitecture
import KatanaCore
import SwiftUI

/// The whole app. Each platform only needs to put this inside of a window.
public struct KatanaRootView: View {

    @State private var store = Store(initialState: AppFeature.State()) { AppFeature() }

    private let firstSource: AmpClient.Source

    /// With `simulated` on we start with the amp that lives in memory, good for working on the app away from the real one.
    public init(simulated: Bool = false) {
        firstSource = simulated ? .simulated : .hardware
    }

    public var body: some View {
        NavigationSplitView {
            PresetListView(store: store.scope(state: \.presets, action: \.presets))
                .navigationSplitViewColumnWidth(min: 240, ideal: 270)
                .disabled(!store.isConnected)
        } detail: {
            detail
                .toolbar { ConnectionMenu(store: store) }
        }
        .task { store.send(.connectTapped(firstSource)) }
    }

    @ViewBuilder private var detail: some View {
        switch store.connection {
        case .connecting:
            ProgressView("Looking for the amp...")
        case let .disconnected(reason):
            ContentUnavailableView {
                Label("No amp", systemImage: "cable.connector.slash")
            } description: {
                Text(reason ?? "Plug in the Katana:GO with a USB-C cable.")
            } actions: {
                Button("Try again") { store.send(.connectTapped(.hardware)) }
                    .buttonStyle(.borderedProminent)
                Button("Use the simulated amp") { store.send(.connectTapped(.simulated)) }
            }
        case .connected:
            RigView(
                presets: store.scope(state: \.presets, action: \.presets),
                sound: store.scope(state: \.sound, action: \.sound)
            )
        }
    }
}

private struct ConnectionMenu: ToolbarContent {

    let store: StoreOf<AppFeature>

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("Connect to the Katana") { store.send(.connectTapped(.hardware)) }
                Button("Use the simulated amp") { store.send(.connectTapped(.simulated)) }
                Divider()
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

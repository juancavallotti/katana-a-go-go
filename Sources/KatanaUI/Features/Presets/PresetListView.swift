import ComposableArchitecture
import KatanaCore
import SwiftUI

/// The sounds we can play: ours first, and then the banks like the amp has them.
struct PresetListView: View {

    @Bindable var store: StoreOf<PresetsFeature>

    @FocusState private var isSearching: Bool
    @State private var renaming: SavedSound?
    @State private var deleting: SavedSound?

    var body: some View {
        List(selection: selection) {
            if !store.visibleSounds.isEmpty {
                Section("My Sounds") {
                    ForEach(store.visibleSounds) { saved in
                        row(.mine(saved.id), name: saved.name)
                            .contextMenu {
                                Button("Rename...") { renaming = saved }
                                Button("Delete...", role: .destructive) { deleting = saved }
                            }
                    }
                }
            }
            ForEach(store.visibleBanks) { bank in
                Section("Bank \(bank.name)") {
                    ForEach(bank.presets) { row(.preset($0.slot), number: $0.slot.number, name: $0.name) }
                }
            }
        }
        .overlay { if store.visibleSounds.isEmpty && store.visiblePresets.isEmpty { nothing } }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 8) {
                searchField
                Picker("Show", selection: $store.filter) {
                    ForEach(PresetsFeature.Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .renameSoundDialog($renaming, store: store)
        .deleteSoundDialog($deleting, store: store)
    }

    //the one that comes with the system doesn't tell us when it has the keyboard until macOS 15, and we need to know.
    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search sounds", text: $store.search)
                .textFieldStyle(.plain)
                .focused($isSearching)
                .onKeyPress(.escape) {
                    store.search = ""
                    isSearching = false
                    return .handled
                }
            if !store.search.isEmpty {
                Button("Clear search", systemImage: "xmark.circle.fill") { store.search = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 7))
        .onChange(of: isSearching) { store.isSearching = isSearching }
        .background {
            Button("Search") { isSearching = true }
                .keyboardShortcut("f")
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private func row(_ tone: PresetsFeature.Tone, number: Int? = nil, name: String?) -> some View {
        SoundRow(
            number: number,
            name: name ?? "…",
            isLoading: store.loading == tone,
            isFavorite: store.state.isFavorite(tone),
            toggleFavorite: { store.send(.favoriteTapped(tone)) }
        )
        .tag(tone)
    }

    @ViewBuilder private var nothing: some View {
        if !store.search.isEmpty {
            ContentUnavailableView.search(text: store.search)
        } else if store.filter == .favorites {
            ContentUnavailableView(
                "No favorites yet", systemImage: "star", description: Text("Click the star next to a sound to have it here.")
            )
        } else {
            ContentUnavailableView(
                "No sounds yet", systemImage: "waveform", description: Text("Play with the knobs and click Save Sound on the amp.")
            )
        }
    }

    private var selection: Binding<PresetsFeature.Tone?> {
        Binding(
            get: { store.selected },
            set: { tone in tone.map { _ = store.send(.tapped($0)) } }
        )
    }
}

private struct SoundRow: View {

    let number: Int?
    let name: String
    let isLoading: Bool
    let isFavorite: Bool
    let toggleFavorite: () -> Void

    var body: some View {
        HStack {
            if let number {
                Text("\(number)")
                    .font(.callout.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 20, alignment: .leading)
            }

            Text(name)
                .lineLimit(1)

            Spacer()

            if isLoading {
                ProgressView().controlSize(.small)
            }

            Button(isFavorite ? "Remove from favorites" : "Add to favorites", systemImage: isFavorite ? "star.fill" : "star") {
                toggleFavorite()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(isFavorite ? AnyShapeStyle(.yellow) : AnyShapeStyle(.tertiary))
        }
    }
}

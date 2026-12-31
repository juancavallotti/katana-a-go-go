import ComposableArchitecture
import KatanaCore
import SwiftUI

struct PresetListView: View {

    @Bindable var store: StoreOf<PresetsFeature>

    var body: some View {
        List(selection: selection) {
            ForEach(store.visiblePresets) { preset in
                PresetRow(
                    preset: preset,
                    isLoading: store.loading == preset.slot,
                    isFavorite: store.state.isFavorite(preset.slot),
                    toggleFavorite: { store.send(.favoriteTapped(preset.slot)) }
                )
                .tag(preset.slot)
            }
        }
        .overlay {
            if store.visiblePresets.isEmpty {
                ContentUnavailableView(
                    "No favorites yet",
                    systemImage: "star",
                    description: Text("Tap the star next to a preset to keep it here.")
                )
            }
        }
        .safeAreaInset(edge: .top) {
            Picker("Show", selection: $store.showsOnlyFavorites) {
                Text("All").tag(false)
                Text("Favorites").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal)
            .padding(.vertical, 6)
        }
    }

    private var selection: Binding<PresetSlot?> {
        Binding(
            get: { store.selected },
            set: { slot in slot.map { _ = store.send(.presetTapped($0)) } }
        )
    }
}

private struct PresetRow: View {

    let preset: PresetsFeature.Preset
    let isLoading: Bool
    let isFavorite: Bool
    let toggleFavorite: () -> Void

    var body: some View {
        HStack {
            Text(preset.slot.label)
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .leading)

            Text(preset.name ?? "…")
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

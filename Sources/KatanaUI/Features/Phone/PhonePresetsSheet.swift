#if os(iOS)
import ComposableArchitecture
import KatanaCore
import SwiftUI

/// The 30 presets, and what to do with the sound we are hearing.
struct PhonePresetsSheet: View {

    @Bindable var presets: StoreOf<PresetsFeature>
    let sound: StoreOf<SoundFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    actions
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: height == .compact ? 6 : 3), spacing: 8
                    ) {
                        ForEach(presets.visiblePresets) { cell($0) }
                    }
                    if presets.visiblePresets.isEmpty {
                        ContentUnavailableView(
                            "No favorites yet", systemImage: "star", description: Text("Load a preset and tap the star to keep it here.")
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Show", selection: $presets.showsOnlyFavorites) {
                        Text("All").tag(false)
                        Text("Favorites").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                        .tint(.gray)
                }
            }
        }
        .tint(.white)
    }

    private func cell(_ preset: PresetsFeature.Preset) -> some View {

        let isSelected = preset.slot == presets.selected
        return Button {
            presets.send(.presetTapped(preset.slot))
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                HStack {
                    Text(preset.slot.label).monospacedDigit()
                    Spacer(minLength: 0)
                    if presets.state.isFavorite(preset.slot) { Image(systemName: "star.fill").imageScale(.small) }
                }
                .font(.subheadline.weight(.semibold))
                Text(preset.name ?? "…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 10)
            .frame(height: 48)
            .background(.white.opacity(isSelected ? 0.28 : 0.08), in: .rect(cornerRadius: 10))
            .overlay { if isSelected { RoundedRectangle(cornerRadius: 10).strokeBorder(.white, lineWidth: 1.5) } }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(presets.isLookOnly)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - The sound we are hearing

    @ViewBuilder
    private var actions: some View {
        if presets.isLookOnly {
            Label("The controls are locked, so this is only to look at.", systemImage: "lock.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else if let slot = presets.selected, let playing = sound.sound, !sound.isReading {
            let favorite = presets.state.favoriteSound(of: slot)
            let isPlayingFavorite = favorite?.soundsLike(playing) ?? false

            if sound.isEdited || (favorite != nil && !isPlayingFavorite) {
                HStack {
                    Button(sound.isEdited || favorite == nil ? "Undo changes" : "Play my favorite") { presets.send(.reloadTapped) }
                    Button(presets.state.isFavorite(slot) ? "Update favorite" : "Add to favorites") {
                        presets.send(.soundKept(slot, playing))
                    }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.glass)
            }
        }
    }
}
#endif

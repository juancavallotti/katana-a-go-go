#if os(iOS)
import ComposableArchitecture
import KatanaCore
import SwiftUI

/// Our sounds and the 30 presets, and what to do with the one we are hearing.
struct PhonePresetsSheet: View {

    @Bindable var presets: StoreOf<PresetsFeature>
    let sound: StoreOf<SoundFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var height
    @State private var isSaving = false
    @State private var renaming: SavedSound?
    @State private var deleting: SavedSound?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    actions
                    if !presets.visibleSounds.isEmpty {
                        title("My Sounds")
                        grid {
                            ForEach(presets.visibleSounds) { saved in
                                cell(.mine(saved.id), name: saved.name)
                                    .contextMenu {
                                        Button("Rename", systemImage: "pencil") { renaming = saved }
                                        Button("Delete", systemImage: "trash", role: .destructive) { deleting = saved }
                                    }
                            }
                        }
                    }
                    if !presets.visiblePresets.isEmpty {
                        //there are three in each row, so every row is a bank.
                        title("On the Amp")
                        grid { ForEach(presets.visiblePresets) { cell(.preset($0.slot), label: $0.slot.label, name: $0.name) } }
                    }
                    if presets.visibleSounds.isEmpty && presets.visiblePresets.isEmpty { nothing }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .searchable(text: $presets.search, prompt: "Search sounds")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Show", selection: $presets.filter) {
                        ForEach(PresetsFeature.Filter.allCases, id: \.self) { filter in
                            //the word doesn't fit here.
                            if filter == .favorites {
                                Image(systemName: "star.fill").accessibilityLabel(filter.rawValue).tag(filter)
                            } else {
                                Text(filter.rawValue).tag(filter)
                            }
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 270)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                        .tint(.gray)
                }
            }
        }
        .tint(.white)
        .saveSoundDialog(isPresented: $isSaving, presets: presets, sound: sound)
        .renameSoundDialog($renaming, store: presets)
        .deleteSoundDialog($deleting, store: presets)
        //the arrows of the amp move through what's on the list, and out of here nobody sees the search.
        .onDisappear { presets.search = "" }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
    }

    private func grid(@ViewBuilder _ cells: () -> some View) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: height == .compact ? 6 : 3), spacing: 8, content: cells)
    }

    @ViewBuilder private var nothing: some View {
        if !presets.search.isEmpty {
            ContentUnavailableView.search(text: presets.search)
        } else if presets.filter == .favorites {
            ContentUnavailableView("No favorites yet", systemImage: "star", description: Text("Load a sound and tap the star to have it here."))
        } else {
            ContentUnavailableView("No sounds yet", systemImage: "waveform", description: Text("Play with the knobs and save what you like."))
        }
    }

    private func cell(_ tone: PresetsFeature.Tone, label: String? = nil, name: String?) -> some View {

        let isSelected = tone == presets.selected
        return Button {
            presets.send(.tapped(tone))
            dismiss()
        } label: {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 1) {
                    if let label { Text(label).font(.subheadline.weight(.semibold).monospacedDigit()) }
                    Text(name ?? "…")
                        .font(label == nil ? .footnote.weight(.semibold) : .caption)
                        .foregroundStyle(label == nil ? .primary : .secondary)
                        .lineLimit(label == nil ? 2 : 1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                if presets.state.isFavorite(tone) { Image(systemName: "star.fill").imageScale(.small) }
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
        } else if sound.sound != nil, !sound.isReading {
            HStack {
                if sound.isEdited { Button("Undo changes") { presets.send(.reloadTapped) } }
                Button("Save sound...") { isSaving = true }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.glass)
            .frame(maxWidth: .infinity)
        }
    }
}
#endif

import ComposableArchitecture
import SwiftUI

/// Goes in the toolbar. One of our sounds is saved in its place, and a preset of the amp becomes a new sound of ours,
/// because we never write on the amp.
struct SaveControl: View {

    let presets: StoreOf<PresetsFeature>
    let sound: StoreOf<SoundFeature>

    @State private var isNaming = false

    var body: some View {
        Button("Save", systemImage: "square.and.arrow.down") {
            guard presets.playing != nil else {
                isNaming = true
                return
            }
            if let playing = sound.sound { presets.send(.updated(playing)) }
        }
        .labelStyle(.titleAndIcon)
        .keyboardShortcut("s")
        .disabled(!canSave)
        .help(help)
        .saveSoundDialog(isPresented: $isNaming, presets: presets, sound: sound)
    }

    private var canSave: Bool {
        //while something loads, what we have is half from one sound and half from the other.
        guard sound.sound != nil, !sound.isReading, presets.loading == nil else { return false }
        return presets.playing == nil || sound.isEdited
    }

    private var help: String {
        guard let id = presets.playing, let name = presets.library[id]?.name else {
            return "Keep this sound in My Sounds. The presets on the amp stay the same."
        }
        return sound.isEdited ? "Save the changes in \"\(name)\"" : "\"\(name)\" has nothing new to save"
    }
}

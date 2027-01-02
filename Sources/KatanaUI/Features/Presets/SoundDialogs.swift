import ComposableArchitecture
import KatanaCore
import SwiftUI

extension View {

    /// Asks for a name and keeps what we are hearing. If it's already one of ours, it can also take its place.
    func saveSoundDialog(isPresented: Binding<Bool>, presets: StoreOf<PresetsFeature>, sound: StoreOf<SoundFeature>) -> some View {
        modifier(SaveSoundDialog(isPresented: isPresented, presets: presets, sound: sound))
    }

    func renameSoundDialog(_ saved: Binding<SavedSound?>, store: StoreOf<PresetsFeature>) -> some View {
        modifier(RenameSoundDialog(saved: saved, store: store))
    }

    func deleteSoundDialog(_ saved: Binding<SavedSound?>, store: StoreOf<PresetsFeature>) -> some View {
        confirmationDialog(
            "Delete \"\(saved.wrappedValue?.name ?? "")\"?", isPresented: saved.isPresent, titleVisibility: .visible, presenting: saved.wrappedValue
        ) { sound in
            Button("Delete", role: .destructive) { store.send(.deleted(sound.id)) }
        } message: { _ in
            Text("It's only in the app, so there's no way to get it back.")
        }
    }
}

private struct SaveSoundDialog: ViewModifier {

    @Binding var isPresented: Bool
    let presets: StoreOf<PresetsFeature>
    let sound: StoreOf<SoundFeature>

    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { if $1 { name = presets.selectedName ?? "" } }
            .alert("Save this sound", isPresented: $isPresented) {
                TextField("Name", text: $name)
                Button("Save as New") { if let playing = sound.sound { presets.send(.saved(name: name, playing)) } }
                if let id = presets.playing, let current = presets.library[id] {
                    Button("Replace \"\(current.name)\"") { if let playing = sound.sound { presets.send(.updated(playing)) } }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("It goes to My Sounds, in the app. The presets on the amp stay the same.")
            }
    }
}

private struct RenameSoundDialog: ViewModifier {

    @Binding var saved: SavedSound?
    let store: StoreOf<PresetsFeature>

    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: saved?.id) { name = saved?.name ?? "" }
            .alert("Rename sound", isPresented: $saved.isPresent, presenting: saved) { sound in
                TextField("Name", text: $name)
                Button("Rename") { store.send(.renamed(sound.id, name)) }
                Button("Cancel", role: .cancel) {}
            }
    }
}

extension Binding where Value == SavedSound? {

    fileprivate var isPresent: Binding<Bool> {
        Binding<Bool>(get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil } })
    }
}

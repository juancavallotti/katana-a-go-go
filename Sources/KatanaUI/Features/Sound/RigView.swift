import ComposableArchitecture
import KatanaCore
import SwiftUI

/// The main screen, the amp in the top half and the pedals on the floor.
struct RigView: View {

    let presets: StoreOf<PresetsFeature>
    let sound: StoreOf<SoundFeature>

    var body: some View {
        VStack(spacing: 0) {
            AmpView(presets: presets, sound: sound)
                .frame(maxHeight: .infinity)
            PedalboardView(store: sound)
                .frame(maxHeight: .infinity)
        }
        .environment(\.colorScheme, .dark)
        .overlay {
            if let problem = sound.problem {
                ContentUnavailableView {
                    Label("I couldn't read the sound", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(problem)
                } actions: {
                    Button("Try again") { sound.send(.read) }
                }
                .background(.regularMaterial)
            }
        }
    }
}

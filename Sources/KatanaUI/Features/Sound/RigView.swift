import ComposableArchitecture
import KatanaCore
import SwiftUI

/// The main screen, the amp on top and the pedals on the floor.
struct RigView: View {

    let presets: StoreOf<PresetsFeature>
    let sound: StoreOf<SoundFeature>
    let onModeTapped: () -> Void

    private static let minHeight: CGFloat = 860

    var body: some View {
        GeometryReader { geometry in
            //when it doesn't fit we scroll, that's better than knobs too small to grab.
            let height = max(geometry.size.height, Self.minHeight)
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    AmpView(presets: presets, sound: sound, isCompact: height < 960, onModeTapped: onModeTapped)
                        .frame(height: max(height * 0.38, 310))
                    PedalboardsView(store: sound)
                        .frame(maxHeight: .infinity)
                }
                .frame(height: height)
                .overlayPreferenceValue(CableEnds.self) { AmpCables(ends: $0) }
            }
            .scrollBounceBehavior(.basedOnSize)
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

extension View {

    /// For what's still showing the sound from before, while the new one is on its way.
    func waiting(_ isWaiting: Bool) -> some View {
        opacity(isWaiting ? 0.35 : 1)
            .animation(.easeOut(duration: 0.2), value: isWaiting)
    }
}

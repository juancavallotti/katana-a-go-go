import ComposableArchitecture
import KatanaCore
import SwiftUI

/// What's playing, big enough to read it with a guitar on.
struct CurrentPresetView: View {

    let store: StoreOf<PresetsFeature>

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 4) {
                Text(store.selected?.label ?? "–")
                    .font(.title2.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(name)
                    .font(.system(size: 44, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .opacity(store.loading == nil ? 1 : 0.5)
            }

            HStack(spacing: 16) {
                Button("Previous", systemImage: "chevron.left") { store.send(.previousTapped) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Button("Next", systemImage: "chevron.right") { store.send(.nextTapped) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
            }
            .controlSize(.large)

            if let problem = store.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var name: String {
        store.selected.flatMap { store.presets[id: $0]?.name } ?? "…"
    }
}

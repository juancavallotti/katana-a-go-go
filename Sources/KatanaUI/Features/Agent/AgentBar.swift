import SwiftUI

/// Shows up while the sound has something from an AI agent in it.
struct AgentBar: View {

    let work: AgentWork
    let undo: () -> Void
    let keep: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "wand.and.sparkles")
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(work.summary).lineLimit(2)
                Text("An AI agent changed ^[\(work.before.count) setting](inflect: true). Your saved presets are the same.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Undo all of it", action: undo)
            Button("I like it", action: keep)
                .help("Hides this. To have it for later, add it to your favorites.")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

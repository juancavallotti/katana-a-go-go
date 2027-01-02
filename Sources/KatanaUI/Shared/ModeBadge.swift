import KatanaCore
import SwiftUI

/// The metal guitar or bass on the grille.
///
/// We can't change the mode from here, it's done with the buttons of the amp. What it does is to explain how.
struct ModeBadge: View {

    let mode: InstrumentMode
    let onTap: () -> Void

    @Environment(\.skin) private var skin

    var body: some View {
        Button(action: onTap) {
            skin.badge?
                .resizable()
                .scaledToFit()
                .shadow(color: .black.opacity(0.7), radius: 3, y: 3)
                //the picture is mostly air, so the whole rectangle counts.
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("\(mode.rawValue.capitalized) mode. Click to see how to change it.")
        .accessibilityLabel("\(mode.rawValue.capitalized) mode")
        .accessibilityHint("Explains how to change between guitar and bass")
    }
}

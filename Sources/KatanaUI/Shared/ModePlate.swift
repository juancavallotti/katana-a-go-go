import KatanaCore
import SwiftUI

/// Says if the amp is in guitar or bass mode, like a plate screwed to the grille.
///
/// We can't change the mode from here, it's done with the buttons of the amp. What it does is to explain how.
struct ModePlate: View {

    let mode: InstrumentMode
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) { plate }
            .buttonStyle(.plain)
            .help("How to change between guitar and bass")
            .accessibilityLabel("\(mode.rawValue.capitalized) mode")
            .accessibilityHint("Explains how to change between guitar and bass")
    }

    private var plate: some View {
        HStack(spacing: 8) {
            Label(mode.rawValue.uppercased(), systemImage: "guitars.fill")
            Image(systemName: "questionmark.circle").imageScale(.small)
        }
            .font(.callout.weight(.heavy))
            .foregroundStyle(.black)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background {
                //the shadow goes only on the plate, on the letters it looks blurry.
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(white: 0.85))
                    .shadow(color: .black, radius: 2, y: 2)
            }
            .contentShape(.rect)
    }
}

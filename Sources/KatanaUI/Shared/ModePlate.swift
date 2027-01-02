import KatanaCore
import SwiftUI

/// Says if the amp is in guitar or bass mode, like a plate screwed to the grille.
///
/// To change modes the amp has to be turned off and on, so this is not a button.
struct ModePlate: View {

    let mode: InstrumentMode

    var body: some View {
        Label(mode.rawValue.uppercased(), systemImage: "guitars.fill")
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
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(mode.rawValue.capitalized) mode")
    }
}

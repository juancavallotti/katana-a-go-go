import KatanaCore
import SwiftUI

/// What changes of the amp and the floor with the mode, so we know which one it is without reading anything.
///
/// The guitar is blue and the bass is black. Knobs, jacks and pedals are the same in both. Until the amp tells us the
/// mode it's black too, but with nothing on the grille.
struct Skin {

    var ampCovering = Artwork.ampCovering
    var ampGrille = Artwork.ampGrille
    var ampPanel = Artwork.ampPanel
    var pedalboard = Artwork.pedalboard
    var cabinet = Artwork.cabinet
    var badge: Image?

    init(mode: InstrumentMode?) {
        switch mode {
        case .guitar:
            ampCovering = Artwork.image("guitar-amp-covering")
            ampGrille = Artwork.image("guitar-amp-grille")
            ampPanel = Artwork.image("guitar-amp-panel")
            pedalboard = Artwork.image("guitar-pedalboard")
            badge = Artwork.image("guitar-badge")
        case .bass:
            cabinet = Artwork.image("bass-cabinet")
            badge = Artwork.image("bass-badge")
        case nil:
            break
        }
    }
}

extension EnvironmentValues {
    @Entry var skin = Skin(mode: nil)
}

extension ShapeStyle where Self == Color {

    /// For the small text that goes on top of a skin, the usual gray gets lost over the colors.
    static var overSkin: Color { .white.opacity(0.8) }
}

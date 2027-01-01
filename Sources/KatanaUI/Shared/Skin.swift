import KatanaCore
import SwiftUI

/// What changes of the amp and the floor with the mode, so we know which one it is without reading anything.
///
/// Knobs, jacks and pedals are the same in both. Until the amp tells us the mode everything is black.
struct Skin {

    let ampCovering: Image
    let ampGrille: Image
    let ampPanel: Image
    let pedalboard: Image
    let cabinet: Image
    let badge: Image?

    init(mode: InstrumentMode?) {
        switch mode {
        case .guitar: self = Skin("guitar", cabinet: Artwork.cabinet)
        case .bass: self = Skin("bass", cabinet: Artwork.image("bass-cabinet"))
        case nil:
            ampCovering = Artwork.ampCovering
            ampGrille = Artwork.ampGrille
            ampPanel = Artwork.ampPanel
            pedalboard = Artwork.pedalboard
            cabinet = Artwork.cabinet
            badge = nil
        }
    }

    private init(_ name: String, cabinet: Image) {
        ampCovering = Artwork.image("\(name)-amp-covering")
        ampGrille = Artwork.image("\(name)-amp-grille")
        ampPanel = Artwork.image("\(name)-amp-panel")
        pedalboard = Artwork.image("\(name)-pedalboard")
        badge = Artwork.image("\(name)-badge")
        self.cabinet = cabinet
    }
}

extension EnvironmentValues {
    @Entry var skin = Skin(mode: nil)
}

extension ShapeStyle where Self == Color {

    /// For the small text that goes on top of a skin, the usual gray gets lost over the colors.
    static var overSkin: Color { .white.opacity(0.8) }
}

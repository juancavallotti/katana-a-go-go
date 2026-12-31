import SwiftUI

/// The pictures we use. Labels, pointers and lights are drawn in code on top of them, so replacing a picture is
/// only a matter of replacing the file in Artwork.xcassets.
enum Artwork {

    static let ampCovering = image("amp-covering")
    static let ampPanel = image("amp-panel")
    static let ampGrille = image("amp-grille")
    static let ampHandle = image("amp-handle")
    /// This is the top left one, the others are the same picture flipped.
    static let ampCorner = image("amp-corner")
    static let logo = image("logo")
    static let cabinet = image("cab-mic")
    static let ampJack = image("amp-jack")
    static let ampSwitchOff = image("amp-switch-off")
    static let ampSwitchOn = image("amp-switch-on")
    static let ampKnob = image("amp-knob")
    static let pedalboard = image("pedalboard")
    static let pedalBody = image("pedal-body")
    static let pedalBodyWide = image("pedal-body-wide")
    static let sliderCap = image("slider-cap")
    /// Only the elbow, the tip is inside the pedal. The cable leaves by the bottom.
    static let cablePlug = image("cable-plug")
    /// The same plug seen from the front, sitting on a jack.
    static let cablePlugFront = image("cable-plug-front")
    static let pedalKnob = image("pedal-knob")
    static let tunerMeter = image("tuner-meter")
    /// Without color, so it can be tinted with whatever it has to say.
    static let tunerLamp = image("tuner-lamp")
    static let ledOff = image("led-off")

    /// The part of the meter behind the glass, measured on the picture.
    static let tunerWindow = CGRect(x: 0.071, y: 0.188, width: 0.858, height: 0.63)

    /// Width divided by height.
    static let pedalBodyRatio: CGFloat = 600 / 987

    /// How much of the pedal is above the rubber part.
    static let pedalFaceShare: CGFloat = 0.54

    /// The same for the wide one, it has more room above the rubber.
    static let widePedalFaceShare: CGFloat = 0.65

    /// How many normal pedals fit in a wide one.
    static let widePedalWidth: CGFloat = 2.3

    private static func image(_ name: String) -> Image {
        Image(name, bundle: .module)
    }
}

extension View {

    /// Covers the background by repeating the texture.
    func texture(_ image: Image) -> some View {
        background { image.resizable(resizingMode: .tile) }
    }
}

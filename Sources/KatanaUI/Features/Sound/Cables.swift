import SwiftUI

/// The two stretches of cable of the rig, each one with its color so it's easy to follow with the eyes.
enum CableRoute {

    /// From the instrument, through the first board and up to the amp.
    case beforeTheAmp
    /// Down from the amp, through the second board and out to the speaker.
    case afterTheAmp

    /// Room on each side of the boards for the cables that go up and down.
    static let gutter: CGFloat = 52

    var color: Color {
        switch self {
        case .beforeTheAmp: Color(red: 0.93, green: 0.62, blue: 0.18)
        case .afterTheAmp: Color(red: 0.25, green: 0.68, blue: 0.86)
        }
    }
}

/// The cable that arrives to a board, on its left side.
struct CableEntry: View {

    let route: CableRoute
    let headerHeight: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let middle = headerHeight + (size.height - headerHeight) / 2
            let down = size.width * 0.4

            switch route {
            case .beforeTheAmp:
                //the one that comes out of the amp has to go around this board to get to the second one.
                Cable(color: CableRoute.afterTheAmp.color) {
                    $0.move(to: CGPoint(x: down, y: 0))
                    $0.addLine(to: CGPoint(x: down, y: size.height))
                }
                Plug().position(x: down, y: 8)
                Cable(color: route.color) {
                    $0.move(to: CGPoint(x: -4, y: middle))
                    $0.addLine(to: CGPoint(x: size.width, y: middle))
                }
            case .afterTheAmp:
                Cable(color: route.color) {
                    $0.move(to: CGPoint(x: down, y: -2))
                    $0.addCurve(
                        to: CGPoint(x: size.width, y: middle),
                        control1: CGPoint(x: down, y: middle),
                        control2: CGPoint(x: down, y: middle)
                    )
                }
            }
        }
        .frame(width: CableRoute.gutter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The cable that leaves a board, on its right side.
struct CableExit: View {

    let route: CableRoute
    let headerHeight: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let middle = headerHeight + (size.height - headerHeight) / 2
            let up = size.width * 0.6

            switch route {
            case .beforeTheAmp:
                Cable(color: route.color) {
                    $0.move(to: CGPoint(x: 0, y: middle))
                    $0.addCurve(
                        to: CGPoint(x: up, y: 0),
                        control1: CGPoint(x: up, y: middle),
                        control2: CGPoint(x: up, y: middle)
                    )
                }
                Plug().position(x: up, y: 8)
            case .afterTheAmp:
                Cable(color: route.color) {
                    $0.move(to: CGPoint(x: 0, y: middle))
                    $0.addLine(to: CGPoint(x: size.width + 4, y: middle))
                }
                Image(systemName: "hifispeaker.fill")
                    .font(.title)
                    .foregroundStyle(.secondary)
                    .position(x: size.width / 2, y: middle - 30)
            }
        }
        .frame(width: CableRoute.gutter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The bit between two pedals, or between a pedal and the edge of its board.
struct PatchCable: View {

    /// Without a color there's no cable, only its place.
    let color: Color?
    //the edges of the board have no plug, the cable just goes on.
    var hasPlugAtStart = true
    var hasPlugAtEnd = true

    static let plug = CGSize(width: 17, height: 30)

    var body: some View {
        GeometryReader { geometry in
            if let color {
                let size = geometry.size
                let middle = size.height / 2
                let bottom = middle + Self.plug.height / 2 - 2
                let start = hasPlugAtStart ? CGPoint(x: Self.plug.width * Self.cableShare, y: bottom) : CGPoint(x: 0, y: middle)
                let end = hasPlugAtEnd
                    ? CGPoint(x: size.width - Self.plug.width * Self.cableShare, y: bottom)
                    : CGPoint(x: size.width, y: middle)
                //from a plug the cable leaves going down, from the edge it comes in flat.
                let reach = max((end.x - start.x) * 0.5, 0)
                let drop: CGFloat = 26

                Cable(color: color) {
                    $0.move(to: start)
                    $0.addCurve(
                        to: end,
                        control1: hasPlugAtStart ? CGPoint(x: start.x, y: bottom + drop) : CGPoint(x: start.x + reach, y: middle),
                        control2: hasPlugAtEnd ? CGPoint(x: end.x, y: bottom + drop) : CGPoint(x: end.x - reach, y: middle)
                    )
                }
                if hasPlugAtStart {
                    plug.position(x: Self.plug.width / 2 - 1, y: middle)
                }
                if hasPlugAtEnd {
                    plug.scaleEffect(x: -1).position(x: size.width - Self.plug.width / 2 + 1, y: middle)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Where the cable comes out, measured on the picture.
    private static let cableShare: CGFloat = 0.65

    private var plug: some View {
        Artwork.cablePlug
            .resizable()
            .frame(width: Self.plug.width, height: Self.plug.height)
            .shadow(color: .black.opacity(0.6), radius: 2, y: 2)
    }
}

/// Three strokes on the same path: the cable, the shadow and the light on top.
private struct Cable: View {

    let color: Color
    let path: Path

    init(color: Color, _ draw: (inout Path) -> Void) {
        self.color = color
        path = Path(draw)
    }

    var body: some View {
        ZStack {
            path.stroke(color.shadow(.inner(color: .black.opacity(0.8), radius: 1)), style: StrokeStyle(lineWidth: 7, lineCap: .butt))
                .shadow(color: .black.opacity(0.7), radius: 4, y: 5)
            path.stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .butt))
            path.stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, lineCap: .butt))
        }
    }
}

/// Where a cable goes into the amp. For now it's drawn in code, a picture can take its place.
private struct Plug: View {

    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(LinearGradient(colors: [.gray, .white, .gray], startPoint: .leading, endPoint: .trailing))
            .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(.black.opacity(0.4)) }
            .frame(width: 14, height: 24)
            .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
    }
}

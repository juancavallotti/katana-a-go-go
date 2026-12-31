import SwiftUI

/// The two stretches of cable of the rig, each one with its color so it's easy to follow with the eyes.
enum CableRoute {

    /// From the instrument, through the first board and up to the amp.
    case beforeTheAmp
    /// Down from the amp, through the second board and out to the speaker.
    case afterTheAmp

    /// Room on each side of the boards for the long cables.
    static let gutter: CGFloat = 60

    var color: Color {
        switch self {
        case .beforeTheAmp: Color(red: 0.93, green: 0.62, blue: 0.18)
        case .afterTheAmp: Color(red: 0.25, green: 0.68, blue: 0.86)
        }
    }

    /// Where the board has to be connected to get to the amp.
    var ampSide: CableEnd { self == .beforeTheAmp ? .firstBoard : .secondBoard }

    /// What's on the other end of the board.
    var farSymbol: String { self == .beforeTheAmp ? "guitars.fill" : "hifispeaker.fill" }
}

/// The places where the long cables start and end. They are in different views, so each one says where it is and
/// `AmpCables` connects them from above.
enum CableEnd: Hashable {
    case ampInput
    case ampOutput
    case firstBoard
    case secondBoard
}

struct CableEnds: PreferenceKey {

    static var defaultValue: [CableEnd: Anchor<CGPoint>] { [:] }

    static func reduce(value: inout [CableEnd: Anchor<CGPoint>], nextValue: () -> [CableEnd: Anchor<CGPoint>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {

    func cableEnd(_ end: CableEnd) -> some View {
        anchorPreference(key: CableEnds.self, value: .center) { [end: $0] }
    }
}

/// The two cables between the jacks of the amp and the boards.
struct AmpCables: View {

    let ends: [CableEnd: Anchor<CGPoint>]

    var body: some View {
        GeometryReader { geometry in
            if let input = ends[.ampInput], let output = ends[.ampOutput],
               let first = ends[.firstBoard], let second = ends[.secondBoard] {
                cable(.afterTheAmp, from: geometry[output], to: geometry[second], x: 18)
                cable(.beforeTheAmp, from: geometry[input], to: geometry[first], x: 40)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Hangs from the jack, goes down along the edge at `x`, and turns into the board.
    @ViewBuilder
    private func cable(_ route: CableRoute, from jack: CGPoint, to board: CGPoint, x: CGFloat) -> some View {
        let bend: CGFloat = 22
        let edge = jack.y + 110

        Cable(color: route.color) {
            $0.move(to: CGPoint(x: jack.x, y: jack.y + 12))
            $0.addCurve(
                to: CGPoint(x: x, y: edge),
                control1: CGPoint(x: jack.x, y: jack.y + 75),
                control2: CGPoint(x: x, y: jack.y + 50)
            )
            $0.addLine(to: CGPoint(x: x, y: board.y - bend))
            $0.addQuadCurve(to: CGPoint(x: x + bend, y: board.y), control: CGPoint(x: x, y: board.y))
            $0.addLine(to: board)
        }
        Plug().position(x: jack.x, y: jack.y + 5)
    }
}

/// The side of a board that goes to the amp. The cable itself comes from `AmpCables`.
struct AmpSide: View {

    let end: CableEnd
    let headerHeight: CGFloat

    var body: some View {
        Color.clear
            .overlay(alignment: .trailing) {
                Color.clear
                    .frame(width: 0, height: 0)
                    .cableEnd(end)
            }
            .padding(.top, headerHeight)
            .frame(width: CableRoute.gutter)
    }
}

/// The other side, where the instrument comes in or the sound goes out.
struct FarSide: View {

    let route: CableRoute
    let headerHeight: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let middle = geometry.size.height / 2
            Cable(color: route.color) {
                $0.move(to: CGPoint(x: 0, y: middle))
                $0.addLine(to: CGPoint(x: geometry.size.width + 4, y: middle))
            }
            Image(systemName: route.farSymbol)
                .font(.title)
                .foregroundStyle(.secondary)
                .position(x: geometry.size.width / 2, y: middle - 30)
        }
        .padding(.top, headerHeight)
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

/// What sticks out of a jack of the amp. For now it's drawn in code, a picture can take its place.
private struct Plug: View {

    var body: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 5)
                .fill(LinearGradient(colors: [.gray, .white, .gray], startPoint: .leading, endPoint: .trailing))
                .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(.black.opacity(0.4)) }
                .frame(width: 16, height: 22)
            RoundedRectangle(cornerRadius: 2)
                .fill(.black)
                .frame(width: 10, height: 12)
        }
        .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
    }
}

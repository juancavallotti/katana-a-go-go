import KatanaCore
import SwiftUI

/// Where everything goes on one of the boards of the phone: the pedals, the plugs and the cable.
///
/// The phone has a page for each board, with the amp in the middle. Both boards are the same drawing: the far end
/// (instrument or speaker) enters by the outer edge of the page, the cable goes down row by row, and leaves by the
/// edge that touches the amp. So here we work out the first one, and the second is what we would see in a mirror.
struct BoardLayout {

    struct Spot: Equatable, Identifiable {
        let pedal: Pedal
        let frame: CGRect

        var id: Pedal { pedal }
    }

    struct PlugSpot: Equatable {
        let center: CGPoint
        let isFlipped: Bool
    }

    private(set) var spots: [Spot] = []
    private(set) var plugs: [PlugSpot] = []
    private(set) var cable = Path()
    /// Where the cable leaves the page on the side of the instrument or the speaker.
    private(set) var farEnd = CGPoint.zero

    static let plug = CGSize(width: 13, height: 23)

    //the wide picture, compared to the width of a normal pedal.
    private static let wideWidth: CGFloat = 2.4
    private static let wideHeight = wideWidth * 753 / 1200
    private static let normalHeight = 1 / Artwork.pedalBodyRatio
    //room between two pedals for a plug on each side.
    private static let gap: CGFloat = 26
    private static let biggestPedal: CGFloat = 128

    /// `pedals` come in the order of the signal, and `ampEdge` is how low the cable crosses to the page of the amp.
    init(pedals: [Pedal], route: CableRoute, area: CGRect, pageWidth: CGFloat, ampEdge: CGFloat, isLandscape: Bool) {

        let fromFar = route == .beforeTheAmp ? pedals : pedals.reversed()
        guard !fromFar.isEmpty else { return }

        let rows = isLandscape ? [fromFar] : Self.rows(of: fromFar)
        let frames = isLandscape ? Self.oneRow(fromFar, in: area) : Self.stack(rows, in: area, pageWidth: pageWidth)
        spots = zip(rows.joined(), frames.joined()).map { Spot(pedal: $0, frame: $1) }
        connect(frames, pageWidth: pageWidth, ampEdge: ampEdge)

        if route == .afterTheAmp { mirror(pageWidth) }
    }

    /// The normal ones in two rows and each wide one on its own. The EQs are always next to the amp, so this follows the signal.
    private static func rows(of pedals: [Pedal]) -> [[Pedal]] {
        let normal = pedals.filter { !$0.isWide }
        let half = (normal.count + 1) / 2
        let ret = [Array(normal.prefix(half)), Array(normal.dropFirst(half))] + pedals.filter(\.isWide).map { [$0] }
        return ret.filter { !$0.isEmpty }
    }

    private static func size(of pedal: Pedal, _ width: CGFloat) -> CGSize {
        CGSize(width: width * (pedal.isWide ? wideWidth : 1), height: width * (pedal.isWide ? wideHeight : normalHeight))
    }

    /// The first row goes left to right, the next one comes back, and so on.
    private static func stack(_ rows: [[Pedal]], in area: CGRect, pageWidth: CGFloat) -> [[CGRect]] {

        let columns = CGFloat(rows.map(\.count).max() ?? 1)
        //on the sides goes the cable that turns to the next row, with three pedals it has to squeeze.
        let side: CGFloat = columns > 2 ? 28 : 60
        let span = pageWidth - side * 2
        let heights = rows.reduce(0) { $0 + size(of: $1[0], 1).height }

        let width = min(
            (span - (columns - 1) * gap) / columns,
            (area.height - CGFloat(rows.count - 1) * 14) / heights,
            (pageWidth - 88) / wideWidth,
            biggestPedal
        )
        let space = (area.height - heights * width) / CGFloat(rows.count)

        var top = area.minY + space / 2
        return rows.enumerated().map { index, row in
            let size = size(of: row[0], width)
            let step = row.count > 1 ? (span - size.width) / CGFloat(row.count - 1) : 0
            let start = row.count > 1 ? side : (pageWidth - size.width) / 2
            let ret = row.indices.map { CGRect(origin: CGPoint(x: start + step * CGFloat($0), y: top), size: size) }
            top += size.height + space
            return index.isMultiple(of: 2) ? ret : ret.reversed()
        }
    }

    /// With the phone on its side there's only room for one.
    private static func oneRow(_ pedals: [Pedal], in area: CGRect) -> [[CGRect]] {

        let units = pedals.reduce(0) { $0 + size(of: $1, 1).width }
        let gaps = CGFloat(pedals.count - 1) * gap
        let width = min((area.width - gaps) / units, area.height / normalHeight, biggestPedal)

        var x = area.midX - (units * width + gaps) / 2
        return [pedals.map {
            let size = size(of: $0, width)
            defer { x += size.width + gap }
            return CGRect(origin: CGPoint(x: x, y: area.midY - size.height / 2), size: size)
        }]
    }

    // MARK: - The cable

    private mutating func connect(_ rows: [[CGRect]], pageWidth: CGFloat, ampEdge: CGFloat) {

        //from here on we only care about how they look, left to right.
        let rows = rows.map { $0.sorted { $0.minX < $1.minX } }

        let first = plugIn(rows[0][0], onTheRight: false)
        farEnd = CGPoint(x: 0, y: first.y + 20)
        cable.move(to: first)
        cable.addCurve(to: farEnd, control1: CGPoint(x: first.x, y: first.y + 22), control2: CGPoint(x: first.x / 2, y: farEnd.y))

        for (index, row) in rows.enumerated() {

            for (left, right) in zip(row, row.dropFirst()) {
                let start = plugIn(left, onTheRight: true), end = plugIn(right, onTheRight: false)
                cable.move(to: start)
                cable.addCurve(to: end, control1: CGPoint(x: start.x, y: start.y + 18), control2: CGPoint(x: end.x, y: end.y + 18))
            }

            let endsOnTheRight = index.isMultiple(of: 2)
            let last = endsOnTheRight ? row[row.count - 1] : row[0]
            let start = plugIn(last, onTheRight: endsOnTheRight)
            cable.move(to: start)

            guard index + 1 < rows.count else {
                //when it ends on the wrong side it goes back under the pedals.
                let landing = endsOnTheRight ? pageWidth : min(start.x + 60, pageWidth)
                cable.addCurve(
                    to: CGPoint(x: landing, y: ampEdge),
                    control1: CGPoint(x: start.x, y: (start.y + ampEdge) / 2),
                    control2: CGPoint(x: start.x, y: ampEdge)
                )
                cable.addLine(to: CGPoint(x: pageWidth, y: ampEdge))
                return
            }

            let next = rows[index + 1]
            let target = endsOnTheRight ? next[next.count - 1] : next[0]
            let end = plugIn(target, onTheRight: endsOnTheRight)
            let x = endsOnTheRight
                ? min(max(last.maxX, target.maxX) + 18, pageWidth - 8)
                : max(min(last.minX, target.minX) - 18, 8)
            cable.addCurve(
                to: CGPoint(x: x, y: start.y + 50),
                control1: CGPoint(x: start.x, y: start.y + 24), control2: CGPoint(x: x, y: start.y + 14)
            )
            cable.addLine(to: CGPoint(x: x, y: end.y - 6))
            cable.addCurve(to: end, control1: CGPoint(x: x, y: end.y + 26), control2: CGPoint(x: end.x, y: end.y + 24))
        }
    }

    /// Puts a plug on a side of the pedal and gives back where its cable starts.
    private mutating func plugIn(_ pedal: CGRect, onTheRight: Bool) -> CGPoint {
        let out: CGFloat = onTheRight ? 1 : -1
        let center = CGPoint(x: (onTheRight ? pedal.maxX : pedal.minX) + out * (Self.plug.width / 2 - 1), y: pedal.midY)
        plugs.append(PlugSpot(center: center, isFlipped: !onTheRight))
        return CGPoint(
            x: center.x + out * Self.plug.width * (PatchCable.cableShare - 0.5),
            y: center.y + Self.plug.height / 2 - 1
        )
    }

    private mutating func mirror(_ pageWidth: CGFloat) {
        spots = spots.map {
            let frame = $0.frame
            return Spot(pedal: $0.pedal, frame: CGRect(origin: CGPoint(x: pageWidth - frame.maxX, y: frame.minY), size: frame.size))
        }
        plugs = plugs.map { PlugSpot(center: CGPoint(x: pageWidth - $0.center.x, y: $0.center.y), isFlipped: !$0.isFlipped) }
        cable = cable.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: pageWidth, ty: 0))
        farEnd.x = pageWidth - farEnd.x
    }
}

import KatanaCore
import SwiftUI
import Testing
@testable import KatanaUI

struct BoardLayoutTests {

    static let screens: [(CGSize, isLandscape: Bool)] = [
        //the smallest and the biggest iPhone with USB-C.
        (CGSize(width: 390, height: 844), false), (CGSize(width: 440, height: 956), false),
        (CGSize(width: 844, height: 390), true), (CGSize(width: 956, height: 440), true),
    ]

    /// Every way the pedals can end up: the chains of the guitar and the bass, with each EQ on any side of the amp.
    static let sounds: [Sound] = Array(0...8).flatMap { chain in
        (0..<4).map { sides in
            var ret = Sound()
            ret[AmpPanel.type] = AmpPanel.types(for: chain < 7 ? .guitar : .bass)[0].value
            ret[SignalChain.chain] = chain
            ret[Pedal.eq1.positionParameter!] = sides & 1
            ret[Pedal.eq2.positionParameter!] = sides >> 1
            return ret
        }
    }

    private func layout(_ sound: Sound, _ route: CableRoute, _ size: CGSize, _ isLandscape: Bool) -> (BoardLayout, CGRect) {
        let boards = SignalChain.boards(of: sound)!
        let area = isLandscape
            ? CGRect(x: 62, y: 110, width: size.width - 124, height: size.height - 158)
            : CGRect(x: 16, y: 150, width: size.width - 32, height: size.height - 250)
        let pedals = route == .beforeTheAmp ? boards.before : boards.after
        let edge = area.maxY + (isLandscape ? 10 : -14)
        return (BoardLayout(pedals: pedals, route: route, area: area, pageWidth: size.width, ampEdge: edge, isLandscape: isLandscape), area)
    }

    @Test(arguments: sounds, [CableRoute.beforeTheAmp, .afterTheAmp])
    func everyPedalFitsWithoutTouchingAnother(sound: Sound, route: CableRoute) {
        for (size, isLandscape) in Self.screens {
            let (board, area) = layout(sound, route, size, isLandscape)
            let boards = SignalChain.boards(of: sound)!

            #expect(Set(board.spots.map(\.pedal)) == Set(route == .beforeTheAmp ? boards.before : boards.after))
            for spot in board.spots {
                #expect(area.insetBy(dx: -1, dy: -1).contains(spot.frame), "\(spot.pedal) is out of the board on \(size)")
                #expect(spot.frame.width >= 44, "\(spot.pedal) is too small for a finger on \(size)")
                for other in board.spots where other.pedal != spot.pedal {
                    #expect(!spot.frame.intersects(other.frame), "\(spot.pedal) is on top of \(other.pedal) on \(size)")
                }
            }
        }
    }

    /// If this one breaks, the cable jumps when we swipe from the board to the amp.
    @Test(arguments: sounds, [CableRoute.beforeTheAmp, .afterTheAmp])
    func theCableLeavesByBothSides(sound: Sound, route: CableRoute) {
        for (size, isLandscape) in Self.screens {
            let (board, area) = layout(sound, route, size, isLandscape)
            let edge = area.maxY + (isLandscape ? 10 : -14)

            #expect(abs(board.cable.currentPoint!.y - edge) < 0.01)
            #expect(abs(board.cable.currentPoint!.x - (route == .beforeTheAmp ? size.width : 0)) < 0.01)
            #expect(abs(board.farEnd.x - (route == .beforeTheAmp ? 0 : size.width)) < 0.01)
            //each pedal has a plug to come in and another one to go out.
            #expect(board.plugs.count == board.spots.count * 2)
        }
    }

    /// The signal comes in from the outer edge, so the first pedal of the chain is far from the amp.
    @Test func theFirstPedalIsNextToTheInstrument() {
        let (first, _) = layout(Self.sounds[7 * 4], .beforeTheAmp, CGSize(width: 390, height: 844), false)
        #expect(first.spots.min { $0.frame.minY < $1.frame.minY || ($0.frame.minY == $1.frame.minY && $0.frame.minX < $1.frame.minX) }?.pedal == .noise)

        let (second, _) = layout(Self.sounds[7 * 4 + 3], .afterTheAmp, CGSize(width: 390, height: 844), false)
        #expect(second.spots.max { $0.frame.maxY < $1.frame.maxY }?.pedal == .eq1)
    }
}

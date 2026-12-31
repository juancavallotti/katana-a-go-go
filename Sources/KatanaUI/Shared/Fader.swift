import KatanaCore
import SwiftUI

/// One band of a graphic EQ. The same idea as `Knob`, but going up and down for real.
struct Fader: View {

    let parameter: SoundParameter
    let value: Int
    /// The width of the cap, everything else follows from it.
    let size: CGFloat
    let onChange: (Int) -> Void

    @State private var dragStart: Int?
    @State private var isHovered = false

    private static let capRatio: CGFloat = 2.5

    private var capHeight: CGFloat { size / Self.capRatio }
    private var travel: CGFloat { size * 3.6 }
    private var span: Int { max(parameter.range.upperBound - parameter.range.lowerBound, 1) }
    private var share: Double { Double(parameter.clamp(value) - parameter.range.lowerBound) / Double(span) }

    var body: some View {
        VStack(spacing: size * 0.1) {
            track
            Text(dragStart != nil || isHovered ? parameter.text(for: value) : parameter.name)
                .font(.system(size: max(size * 0.34, 9), weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parameter.name)
        .accessibilityValue(parameter.text(for: value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(parameter.clamp(value + 2))
            case .decrement: onChange(parameter.clamp(value - 2))
            @unknown default: break
            }
        }
    }

    private var track: some View {
        ZStack {
            Capsule()
                .fill(.black.opacity(0.55))
                .frame(width: max(size * 0.12, 3))
            //where nothing is added or taken away.
            Rectangle()
                .fill(.white.opacity(0.35))
                .frame(width: size, height: 1)
            Artwork.sliderCap
                .resizable()
                .frame(width: size, height: capHeight)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 2)
                .offset(y: travel * (0.5 - share))
        }
        .frame(width: size, height: travel + capHeight)
        .contentShape(.rect)
        .gesture(drag)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { gesture in
                let start = dragStart ?? value
                dragStart = start
                let moved = -gesture.translation.height / travel * Double(span)
                onChange(parameter.clamp(start + Int(moved.rounded())))
            }
            .onEnded { _ in dragStart = nil }
    }
}

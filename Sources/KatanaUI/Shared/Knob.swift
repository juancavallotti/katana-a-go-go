import KatanaCore
import SwiftUI

/// A knob for any parameter. Drag up or down to move it, like in every other music app.
struct Knob: View {

    let parameter: SoundParameter
    let value: Int
    let image: Image
    let size: CGFloat
    /// Small knobs don't have room for both, so the value takes the place of the name while we look at the knob.
    var isCompact = false
    let onChange: (Int) -> Void

    //where the knob was when the drag started, nil when nobody is touching it.
    @State private var dragStart: Int?
    @State private var isHovered = false

    //moving this many points goes from one end to the other.
    private static let dragLength = 180.0

    var body: some View {
        VStack(spacing: size * 0.06) {
            KnobFace(image: image, share: parameter.share(of: value), size: size)
                .contentShape(Circle())
                .onVerticalDrag { translation in
                    let start = dragStart ?? value
                    dragStart = start
                    let moved = -translation / Self.dragLength * Double(span)
                    onChange(parameter.clamp(start + Int(moved.rounded())))
                } ended: {
                    dragStart = nil
                }

            if isCompact {
                Text(dragStart != nil || isHovered ? parameter.text(for: value) : parameter.name)
                    .font(.system(size: max(size * 0.24, 9), weight: .semibold).monospacedDigit())
                    .minimumScaleFactor(0.7)
            } else {
                Text(parameter.name)
                    .font(.system(size: size * 0.19, weight: .semibold))
                Text(parameter.text(for: value))
                    .font(.system(size: size * 0.18).monospacedDigit())
                    .opacity(dragStart == nil ? 0.7 : 1)
            }
        }
        .lineLimit(1)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parameter.name)
        .accessibilityValue(parameter.text(for: value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(parameter.clamp(value + step))
            case .decrement: onChange(parameter.clamp(value - step))
            @unknown default: break
            }
        }
    }

    private var span: Int { parameter.range.upperBound - parameter.range.lowerBound }

    private var step: Int { max(span / 20, 1) }
}

/// Only the picture of a knob, for the places where there's nothing to turn.
struct KnobFace: View {

    let image: Image
    /// From 0 to 1.
    let share: Double
    let size: CGFloat

    //the pointer goes from 7 to 5 o'clock.
    private static let sweep = 270.0

    var body: some View {
        image
            .resizable()
            .scaledToFit()
            .overlay { pointer }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.5), radius: size * 0.05, y: size * 0.05)
    }

    //the picture has its light coming from above, so only the pointer turns.
    private var pointer: some View {
        Capsule()
            .fill(.white)
            .frame(width: max(size * 0.05, 2), height: size * 0.26)
            .offset(y: -size * 0.25)
            .rotationEffect(.degrees(share * Self.sweep - Self.sweep / 2))
    }
}

extension SoundParameter {

    /// How far it's turned, from 0 to 1.
    func share(of value: Int) -> Double {
        Double(clamp(value) - range.lowerBound) / Double(max(range.upperBound - range.lowerBound, 1))
    }
}

import ComposableArchitecture
import KatanaCore
import SwiftUI

struct TunerView: View {

    let store: StoreOf<TunerFeature>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.skin) private var skin

    private var note: Note? { store.note }

    var body: some View {
        VStack(spacing: 20) {
            TunerMeter(cents: note?.cents, isInTune: note?.isInTune == true)

            HStack(spacing: 36) {
                Lamp(symbol: "♭", color: .orange, isOn: note.map { !$0.isInTune && $0.cents < 0 } ?? false)
                noteName
                Lamp(symbol: "♯", color: .orange, isOn: note.map { !$0.isInTune && $0.cents > 0 } ?? false)
            }

            if store.isAmpTuning {
                Text("This is the tuner of the amp.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if let problem = store.problem {
                Text(problem)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                if store.isWaitingForTheAmp {
                    Text("The amp isn't using its own tuner yet. If your phone is connected to it, close the BOSS app or turn off Bluetooth on the phone. I'll keep trying.")
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("I'm listening to the sound that comes out of the amp, so turn off the octave and pitch effects while you tune.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if !store.isAmpTuning {
                    //the amp has its own reference, this one is only for ours.
                    Stepper(
                        "Pitch \(store.reference) Hz",
                        value: Binding(get: { store.reference }, set: { store.send(.referenceChanged($0)) }),
                        in: TunerFeature.State.references
                    )
                    .monospacedDigit()
                    .fixedSize()
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(maxWidth: 720)
        .texture(skin.ampCovering)
        .environment(\.colorScheme, .dark)
        .task { await store.send(.started).finish() }
    }

    private var noteName: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(note?.name ?? "–")
                .font(.system(size: 84, weight: .bold))
            Text(note.map { "\($0.octave)" } ?? "")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(note?.isInTune == true ? AnyShapeStyle(.green) : AnyShapeStyle(.white))
        .frame(width: 190, height: 96)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(note.map { "\($0.name) \($0.octave), \(Int($0.cents.rounded())) cents" } ?? "No note")
    }
}

/// An old meter with a needle, from 50 cents flat to 50 cents sharp.
struct TunerMeter: View {

    //nil when there's no note, and the needle goes back to rest.
    let cents: Double?
    let isInTune: Bool

    private static let sweep = 21.0

    var body: some View {
        Artwork.tunerMeter
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { geometry in
                    let window = Artwork.tunerWindow
                    face
                        .frame(width: geometry.size.width * window.width, height: geometry.size.height * window.height)
                        .clipShape(.rect(cornerRadius: geometry.size.height * 0.14))
                        .offset(x: geometry.size.width * window.minX, y: geometry.size.height * window.minY)
                }
            }
            .accessibilityHidden(true)
    }

    private var face: some View {
        GeometryReader { geometry in
            let size = geometry.size
            //the window is wide and low, so the needle turns around a point that's far below it.
            let radius = size.width * 1.2
            let pivot = CGPoint(x: size.width / 2, y: radius + size.height * 0.42)

            ZStack {
                ForEach(Array(stride(from: -50, through: 50, by: 5)), id: \.self) { mark in
                    let isLong = mark % 10 == 0
                    line(from: radius, to: radius + (isLong ? 12 : 7), at: angle(for: Double(mark)), around: pivot)
                        .stroke(mark == 0 ? Color(red: 0.1, green: 0.5, blue: 0.15) : .black, lineWidth: isLong ? 2.5 : 1.2)
                    if isLong {
                        Text(mark > 0 ? "+\(mark)" : "\(mark)")
                            .font(.system(size: 14, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.black)
                            .position(point(at: radius + 23, angle(for: Double(mark)), around: pivot))
                    }
                }

                Needle(angle: angle(for: cents ?? -50), pivot: pivot, length: radius + 5)
                    .stroke(isInTune ? Color(red: 0.1, green: 0.5, blue: 0.15) : .red, style: .init(lineWidth: 3, lineCap: .round))
                    .shadow(color: .black.opacity(0.4), radius: 2, x: 2, y: 2)
                    .animation(.spring(duration: 0.25), value: cents)
            }
        }
    }

    private func angle(for cents: Double) -> Double {
        cents / 50 * Self.sweep
    }

    private func point(at radius: CGFloat, _ angle: Double, around pivot: CGPoint) -> CGPoint {
        let radians = angle * .pi / 180
        return CGPoint(x: pivot.x + radius * sin(radians), y: pivot.y - radius * cos(radians))
    }

    private func line(from start: CGFloat, to end: CGFloat, at angle: Double, around pivot: CGPoint) -> Path {
        Path {
            $0.move(to: point(at: start, angle, around: pivot))
            $0.addLine(to: point(at: end, angle, around: pivot))
        }
    }
}

/// A shape of its own so the angle is what gets animated.
private struct Needle: Shape {

    var angle: Double
    let pivot: CGPoint
    let length: CGFloat

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radians = angle * .pi / 180
        return Path {
            $0.move(to: pivot)
            $0.addLine(to: CGPoint(x: pivot.x + length * sin(radians), y: pivot.y - length * cos(radians)))
        }
    }
}

struct Lamp: View {

    let symbol: String
    let color: Color
    let isOn: Bool

    var body: some View {
        VStack(spacing: 4) {
            Artwork.tunerLamp
                .resizable()
                .scaledToFit()
                .colorMultiply(isOn ? color : Color(white: 0.35))
                .shadow(color: isOn ? color : .clear, radius: 12)
                .frame(width: 48, height: 48)
            Text(symbol)
                .font(.system(size: 24, weight: .bold))
        }
        .accessibilityHidden(true)
    }
}

#if os(iOS)
import KatanaCore
import SwiftUI

/// A pedal at the size of a phone. The knobs are too small for a finger, so they only show how they are:
/// the rubber is the switch, and touching anywhere else opens the pedal up close.
struct PocketPedalView: View {

    let pedal: Pedal
    let sound: Sound
    let size: CGSize
    let isLocked: Bool
    let onOpen: () -> Void
    let onStomp: () -> Void

    private var isOn: Bool { sound[pedal.switchParameter] == 1 }
    private var name: String { pedal.name(in: sound.mode) }
    private var faceHeight: CGFloat {
        size.height * (pedal.isWide ? Artwork.widePedalFaceShare : Artwork.pedalFaceShare)
    }

    private var typeName: String {
        guard let type = pedal.typeParameter else { return "Suppressor" }
        return pedal.types(for: sound.mode).first { $0.value == sound[type] }?.name ?? "Type \(sound[type])"
    }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onOpen) {
                face
                    .frame(width: size.width, height: faceHeight, alignment: .top)
                    .contentShape(.rect)
            }
            .accessibilityLabel("\(name), \(typeName)")
            .accessibilityHint("Opens all the settings")

            Button(action: onStomp) {
                Text(name.uppercased())
                    .font(.system(size: min(size.width * 0.14, 16), weight: .heavy))
                    .lineLimit(1)
                    .opacity(isOn ? 1 : 0.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .disabled(isLocked)
            .accessibilityLabel(name)
            .accessibilityValue(isOn ? "On" : "Off")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .frame(width: size.width, height: size.height)
        .background {
            (pedal.isWide ? Artwork.pedalBodyWide : Artwork.pedalBody)
                .resizable()
                .colorMultiply(pedal.color)
                .shadow(color: .black.opacity(0.6), radius: 7, y: 6)
        }
    }

    private var face: some View {
        VStack(spacing: 5) {
            HStack(spacing: 2) {
                Text(typeName)
                    .font(.system(size: size.width < 80 ? 10 : 12, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .shadow(color: .black.opacity(0.7), radius: 1, y: 1)
                Spacer(minLength: 0)
                Led(isOn: isOn, size: 15)
            }
            .frame(height: 16)
            controls
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var controls: some View {
        let knobs = pedal.knobs(in: sound)
        let room = faceHeight - 34

        if pedal.hasSliders(in: sound) {
            HStack(spacing: 0) {
                ForEach(knobs, id: \.self) { knob in
                    slider(share: knob.share(of: sound[knob]), length: room - 4)
                        .frame(maxWidth: .infinity)
                }
            }
        } else {
            let knobSize = min((room - 5) / 2, pedal.isWide ? 30 : size.width * 0.27)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: pedal.isWide ? 6 : 2)
            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(knobs, id: \.self) { knob in
                    KnobFace(image: Artwork.pedalKnob, share: knob.share(of: sound[knob]), size: knobSize)
                }
            }
        }
    }

    private func slider(share: Double, length: CGFloat) -> some View {
        Capsule()
            .fill(.black.opacity(0.55))
            .frame(width: 3, height: length)
            .overlay {
                Artwork.sliderCap
                    .resizable()
                    .frame(width: 15, height: 8)
                    .offset(y: (length - 8) * (0.5 - share))
            }
    }
}
#endif

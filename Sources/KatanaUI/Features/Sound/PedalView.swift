import KatanaCore
import SwiftUI

struct PedalView: View {

    let pedal: Pedal
    let sound: Sound
    let width: CGFloat
    let onChange: (SoundParameter, Int) -> Void

    private var height: CGFloat { width / Artwork.pedalBodyRatio }
    private var name: String { pedal.name(in: sound.mode) }
    private var isOn: Bool { sound[pedal.switchParameter] == 1 }

    var body: some View {
        VStack(spacing: 0) {
            face
                .padding(.horizontal, width * 0.07)
                .padding(.top, width * 0.06)
                .frame(height: height * Artwork.pedalFaceShare, alignment: .top)
            footswitch
        }
        .frame(width: width, height: height)
        .background {
            Artwork.pedalBody
                .resizable()
                .colorMultiply(pedal.color)
                .shadow(color: .black.opacity(0.6), radius: 8, y: 6)
        }
        .foregroundStyle(.white)
    }

    private var face: some View {
        VStack(spacing: width * 0.03) {
            HStack {
                typeMenu
                Spacer(minLength: 0)
                Led(isOn: isOn, size: width * 0.1)
            }

            let knobs = pedal.knobs(in: sound)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: width * 0.02) {
                ForEach(knobs, id: \.self) { parameter in
                    Knob(
                        parameter: parameter,
                        value: sound[parameter],
                        image: Artwork.pedalKnob,
                        size: width * 0.235,
                        isCompact: true,
                        onChange: { onChange(parameter, $0) }
                    )
                }
            }
        }
    }

    private var typeMenu: some View {
        Menu(typeName) {
            Picker("Type", selection: Binding(
                get: { sound[pedal.typeParameter] },
                set: { onChange(pedal.typeParameter, $0) }
            )) {
                ForEach(pedal.types(for: sound.mode), id: \.value) { Text($0.name).tag($0.value) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .font(.system(size: max(width * 0.08, 11), weight: .medium))
        .lineLimit(1)
        .accessibilityLabel("\(name) type")
    }

    /// The whole rubber part is the switch, just like the real ones.
    private var footswitch: some View {
        Button {
            onChange(pedal.switchParameter, isOn ? 0 : 1)
        } label: {
            Text(name.uppercased())
                .font(.system(size: width * 0.115, weight: .heavy))
                .opacity(isOn ? 1 : 0.5)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(isOn ? "On" : "Off")
    }

    private var typeName: String {
        let type = sound[pedal.typeParameter]
        return pedal.types(for: sound.mode).first { $0.value == type }?.name ?? "Type \(type)"
    }
}

private struct Led: View {

    let isOn: Bool
    let size: CGFloat

    var body: some View {
        Artwork.ledOff
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .overlay {
                if isOn {
                    Circle()
                        .fill(RadialGradient(colors: [.white, .red], center: .center, startRadius: 0, endRadius: size * 0.35))
                        .padding(size * 0.14)
                        .shadow(color: .red, radius: size * 0.5)
                }
            }
    }
}

private extension Pedal {

    /// The picture of the pedal is gray, this is what paints it.
    var color: Color {
        switch self {
        case .compressor: Color(red: 0.45, green: 0.50, blue: 0.95)
        case .booster: Color(red: 0.95, green: 0.55, blue: 0.15)
        case .mod: Color(red: 0.35, green: 0.60, blue: 0.95)
        case .fx: Color(red: 0.70, green: 0.45, blue: 0.90)
        case .delay1: Color(red: 0.25, green: 0.70, blue: 0.70)
        case .delay2: Color(red: 0.20, green: 0.55, blue: 0.60)
        case .reverb: Color(red: 0.45, green: 0.72, blue: 0.40)
        }
    }
}

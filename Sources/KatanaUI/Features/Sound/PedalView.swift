import KatanaCore
import SwiftUI

struct PedalView: View {

    let pedal: Pedal
    let sound: Sound
    /// Of a normal pedal, the wide ones take more.
    let width: CGFloat
    let onChange: (SoundParameter, Int) -> Void
    /// Nil when we are already looking at it up close.
    var onOpen: (() -> Void)?

    private var height: CGFloat { width / Artwork.pedalBodyRatio }
    private var faceHeight: CGFloat { height * (pedal.isWide ? Artwork.widePedalFaceShare : Artwork.pedalFaceShare) }

    /// Two rows with their names have to fit above the rubber. The letters stop shrinking at some point, so on a
    /// small pedal it's the knobs that give up the room.
    private var knobSize: CGFloat {
        let title = max(width * 0.08, 11) * 1.3
        let row = (faceHeight - title - width * 0.16) / 2
        return min(width * (pedal.isWide ? 0.27 : 0.235), (row - 11) / 1.06, row / 1.36)
    }

    private var name: String { pedal.name(in: sound.mode) }
    private var isOn: Bool { sound[pedal.switchParameter] == 1 }

    var body: some View {
        VStack(spacing: 0) {
            face
                .padding(.horizontal, width * 0.07)
                .padding(.top, width * 0.06)
                .frame(height: faceHeight, alignment: .top)
            footswitch
        }
        .frame(width: pedal.isWide ? width * Artwork.widePedalWidth : width, height: height)
        .background {
            (pedal.isWide ? Artwork.pedalBodyWide : Artwork.pedalBody)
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
                positionButton
                openButton
                Led(isOn: isOn, size: width * 0.1)
            }

            let knobs = pedal.knobs(in: sound)
            if pedal.hasSliders(in: sound) {
                HStack(spacing: 0) {
                    ForEach(knobs, id: \.self) { parameter in
                        Fader(parameter: parameter, value: sound[parameter], size: width * 0.17, onChange: { onChange(parameter, $0) })
                            .frame(maxWidth: .infinity)
                    }
                }
            } else {
                let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: pedal.isWide ? 6 : 2)
                LazyVGrid(columns: columns, spacing: width * 0.02) {
                    ForEach(knobs, id: \.self) { parameter in
                        Knob(
                            parameter: parameter,
                            value: sound[parameter],
                            image: Artwork.pedalKnob,
                            size: knobSize,
                            isCompact: true,
                            onChange: { onChange(parameter, $0) }
                        )
                    }
                }
            }
        }
    }

    private var labelFont: Font { .system(size: max(width * 0.08, 11), weight: .medium) }

    @ViewBuilder
    private var typeMenu: some View {
        if let type = pedal.typeParameter {
            Menu(typeName(sound[type])) {
                Picker("Type", selection: Binding(
                    get: { sound[type] },
                    set: { onChange(type, $0) }
                )) {
                    ForEach(pedal.types(for: sound.mode), id: \.value) { Text($0.name).tag($0.value) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .font(labelFont)
            .lineLimit(1)
            .accessibilityLabel("\(name) type")
        } else {
            Text("Suppressor")
                .font(labelFont)
                .lineLimit(1)
        }
    }

    /// Pressing it moves the pedal to the other side of the amp.
    @ViewBuilder
    private var positionButton: some View {
        if let position = pedal.positionParameter {
            let isAfter = sound[position] == 1
            Button(isAfter ? "After the amp" : "Before the amp") { onChange(position, isAfter ? 0 : 1) }
                .buttonStyle(.plain)
                .font(labelFont)
                .padding(.horizontal, 6)
                .background(.black.opacity(0.25), in: .capsule)
                .accessibilityLabel("\(name) position")
                .accessibilityValue(isAfter ? "After the amp" : "Before the amp")
        }
    }

    @ViewBuilder
    private var openButton: some View {
        if let onOpen {
            Button(action: onOpen) {
                Image(systemName: "switch.2")
                    .font(labelFont)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Change the type and all the settings")
            .accessibilityLabel("\(name) settings")
        }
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

    private func typeName(_ type: Int) -> String {
        pedal.types(for: sound.mode).first { $0.value == type }?.name ?? "Type \(type)"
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
        case .eq1: Color(red: 0.80, green: 0.42, blue: 0.42)
        case .eq2: Color(red: 0.72, green: 0.36, blue: 0.48)
        case .noise: Color(red: 0.55, green: 0.58, blue: 0.64)
        }
    }
}

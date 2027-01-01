#if os(iOS)
import ComposableArchitecture
import KatanaCore
import SwiftUI

/// The amp, the page in the middle. The cables of the boards come out of its jacks.
struct AmpPage: View {

    let presets: StoreOf<PresetsFeature>
    let sound: StoreOf<SoundFeature>
    let layout: PhoneLayout
    var onModeTapped: () -> Void = {}

    @Environment(\.skin) private var skin

    /// Nil until the amp tells us.
    private var knownMode: InstrumentMode? { sound.sound?.mode ?? presets.mode }
    private var mode: InstrumentMode { knownMode ?? .guitar }
    private var knowsTheOrder: Bool { sound.sound.flatMap(SignalChain.boards) != nil }

    //from the edge of the page to the middle of each jack.
    private var jackX: CGFloat { layout.content.minX + 48 }
    private var jackY: CGFloat { layout.ampEdge - 56 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 10) {
                grille.frame(height: layout.isLandscape ? 72 : 184)
                panel
            }
            .frame(width: layout.content.width, height: layout.content.height)
            .offset(x: layout.content.minX, y: layout.content.minY)

            jacks
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .texture(skin.ampCovering)
    }

    // MARK: - The presets, like the buttons on the amp

    private var grille: some View {
        Group {
            if layout.isLandscape {
                HStack(spacing: 16) {
                    logo.frame(width: 180)
                    bank.frame(width: 200)
                    letters
                }
            } else {
                VStack(spacing: 6) {
                    logo.frame(maxHeight: .infinity)
                    bank
                    letters
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .texture(skin.ampGrille)
        .clipShape(.rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.2)) }
    }

    private var logo: some View {
        Artwork.logo
            .resizable()
            .scaledToFit()
            .shadow(color: .black, radius: 2, y: 2)
            .accessibilityLabel("Katana a go²")
    }

    private var bank: some View {
        HStack(spacing: 4) {
            bankButton("Previous bank", "chevron.left", by: -1)
            VStack(spacing: 1) {
                if let knownMode {
                    HStack(spacing: 4) {
                        Text(knownMode.rawValue.uppercased())
                        Image(systemName: "questionmark.circle").imageScale(.small)
                    }
                    .font(.subheadline.weight(.heavy))
                }
                Text("Bank \(selected.bank) of \(PresetSlot.all.count / PresetSlot.slotsPerBank)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.overSkin)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
            .onTapGesture(perform: onModeTapped)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Explains how to change between guitar and bass")
            bankButton("Next bank", "chevron.right", by: 1)
        }
    }

    private func bankButton(_ name: String, _ symbol: String, by banks: Int) -> some View {
        Button {
            let count = PresetSlot.all.count
            load(PresetSlot.all[(selected.index + banks * PresetSlot.slotsPerBank + count) % count])
        } label: {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(presets.isLookOnly)
        .accessibilityLabel(name)
    }

    private var letters: some View {
        HStack(spacing: 10) {
            ForEach(PresetSlot.all.filter { $0.bank == selected.bank }) { slot in
                let isSelected = slot == presets.selected
                Button { load(slot) } label: {
                    Text(slot.letter)
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(isSelected ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(isSelected ? .white : .black.opacity(0.55), in: .rect(cornerRadius: 9))
                        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.35)) }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(presets.isLookOnly)
                .accessibilityLabel("Preset \(slot.label)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private var selected: PresetSlot { presets.selected ?? PresetSlot.all[0] }

    private func load(_ slot: PresetSlot) { presets.send(.presetTapped(slot)) }

    // MARK: - The knobs

    private var panel: some View {
        VStack(spacing: 10) {
            knobs
            Spacer(minLength: 0)
            if layout.isLandscape {
                HStack(spacing: 14) {
                    ampType.frame(maxWidth: 330)
                    extras
                }
                .padding(.horizontal, 100)
            } else {
                ampType
                extras
                    .frame(height: 76)
                    .padding(.horizontal, 90)
            }
        }
        .waiting(sound.isReading)
        .disabled(sound.sound == nil || sound.isReading || sound.isLookOnly)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .texture(skin.ampPanel)
        .clipShape(.rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.2)) }
    }

    private var knobs: some View {
        let all = AmpPanel.knobs(for: mode)
        let columns = layout.isLandscape ? all.count : (all.count + 1) / 2

        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 12) {
            ForEach(all, id: \.self) { parameter in
                Knob(
                    parameter: parameter,
                    value: sound.sound?[parameter] ?? 0,
                    image: Artwork.ampKnob,
                    size: layout.isLandscape || layout.content.height < 610 ? 62 : 74,
                    onChange: { sound.send(.changed(parameter, $0)) }
                )
            }
        }
    }

    private var ampType: some View {
        Picker("Amp type", selection: value(of: AmpPanel.type)) {
            ForEach(AmpPanel.types(for: mode), id: \.value) { Text($0.name).tag($0.value) }
        }
        .pickerStyle(.segmented)
    }

    /// What each mode has besides the knobs.
    @ViewBuilder
    private var extras: some View {
        switch mode {
        case .bass:
            menu("Shape", AmpPanel.shape, [(0, "No shape")] + (1...AmpPanel.shape.range.upperBound).map { ($0, "Shape \($0)") })
        case .guitar:
            let arrangement = layout.isLandscape ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(spacing: 6))
            arrangement {
                Toggle("Variation", isOn: Binding(
                    get: { sound.sound?[AmpPanel.variation] == 1 },
                    set: { sound.send(.changed(AmpPanel.variation, $0 ? 1 : 0)) }
                ))
                .font(.footnote.weight(.semibold))
                .toggleStyle(.switch)
                menu("Cabinet", SignalChain.cabinet, SignalChain.cabinets(for: .guitar).map { ($0.value, "Cab \($0.name.lowercased())") })
            }
        }
    }

    private func menu(_ name: String, _ parameter: SoundParameter, _ choices: [(value: Int, name: String)]) -> some View {
        Menu {
            Picker(name, selection: value(of: parameter)) {
                ForEach(choices, id: \.value) { Text($0.name).tag($0.value) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(choices.first { $0.value == sound.sound?[parameter] }?.name ?? name)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .accessibilityLabel(name)
    }

    private func value(of parameter: SoundParameter) -> Binding<Int> {
        Binding(get: { sound.sound?[parameter] ?? 0 }, set: { sound.send(.changed(parameter, $0)) })
    }

    // MARK: - The jacks

    private var jacks: some View {
        ZStack(alignment: .topLeading) {
            jack("IN", x: jackX, edge: 0, .beforeTheAmp)
            jack("OUT", x: layout.size.width - jackX, edge: layout.size.width, .afterTheAmp)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func jack(_ label: String, x: CGFloat, edge: CGFloat, _ route: CableRoute) -> some View {

        let bottom = jackY + Plug.size.height * (1 - Plug.capCenter) - 2

        Artwork.ampJack
            .resizable()
            .scaledToFit()
            .frame(width: 34)
            .position(x: x, y: jackY)
        Text(label)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.overSkin)
            .position(x: x + (edge == 0 ? 32 : -34), y: jackY)

        if knowsTheOrder {
            Cable(color: route.color) {
                $0.move(to: CGPoint(x: x, y: bottom))
                $0.addCurve(
                    to: CGPoint(x: edge, y: layout.ampEdge),
                    control1: CGPoint(x: x, y: bottom + 22), control2: CGPoint(x: (x * 2 + edge) / 3, y: layout.ampEdge)
                )
            }
            Plug().position(x: x, y: jackY + Plug.size.height * (0.5 - Plug.capCenter))
        }
    }
}
#endif

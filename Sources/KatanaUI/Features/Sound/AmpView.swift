import ComposableArchitecture
import KatanaCore
import SwiftUI

struct AmpView: View {

    let presets: StoreOf<PresetsFeature>
    let sound: StoreOf<SoundFeature>
    /// Without the handle, to leave more room for the pedals.
    var isCompact = false
    let onModeTapped: () -> Void

    @Environment(\.skin) private var skin

    /// Nil until the amp tells us.
    private var knownMode: InstrumentMode? { sound.sound?.mode ?? presets.mode }
    private var mode: InstrumentMode { knownMode ?? .guitar }

    var body: some View {
        VStack(spacing: 12) {
            if !isCompact {
                Artwork.ampHandle
                    .resizable()
                    .scaledToFit()
                    .frame(width: 260)
                    .shadow(color: .black.opacity(0.6), radius: 4, y: 4)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 12) {
                display
                CabinetView(store: sound)
            }
            panel
        }
        .padding(.horizontal, 32)
        .padding(.top, isCompact ? 18 : 10)
        .padding(.bottom, isCompact ? 18 : 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .texture(skin.ampCovering)
        .overlay { corners }
    }

    /// What's playing, big enough to read it with a guitar on.
    private var display: some View {
        HStack(spacing: 16) {
            Button("Previous", systemImage: "chevron.left") { presets.send(.previousTapped) }
                .keyboardShortcut(.leftArrow, modifiers: [])

            VStack(spacing: 2) {
                Text(presets.selected?.label ?? "–")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.overSkin)
                Text(name)
                    .font(.system(size: 34, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                HStack(spacing: 8) {
                    if sound.isReading { ProgressView().controlSize(.small) }
                    Text(status)
                        .foregroundStyle(presets.problem == nil ? AnyShapeStyle(.overSkin) : AnyShapeStyle(.orange))
                }
                .font(.callout)
                .frame(height: 20)
            }
            .frame(maxWidth: 460)

            Button("Next", systemImage: "chevron.right") { presets.send(.nextTapped) }
                .keyboardShortcut(.rightArrow, modifiers: [])
        }
        .disabled(presets.isLookOnly)
        .labelStyle(.iconOnly)
        .controlSize(.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .texture(skin.ampGrille)
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.12)) }
        .overlay(alignment: .topLeading) { logo }
        .overlay(alignment: .topTrailing) {
            if let knownMode {
                VStack(alignment: .trailing, spacing: 6) {
                    ModePlate(mode: knownMode, onTap: onModeTapped)
                    skin.badge?
                        .resizable()
                        .scaledToFit()
                        .frame(width: isCompact ? 110 : 170)
                        .shadow(color: .black.opacity(0.7), radius: 3, y: 3)
                        .accessibilityHidden(true)
                }
                .padding(12)
            }
        }
    }

    private var logo: some View {
        Artwork.logo
            .resizable()
            .scaledToFit()
            //in a small window the big one ends on top of the button.
            .frame(width: isCompact ? 110 : 190)
            .shadow(color: .black, radius: 2, y: 2)
            .padding(12)
            .accessibilityLabel("Katana a go²")
    }

    private var panel: some View {
        HStack(spacing: 12) {
            //the output goes on the outside, that way its cable gets to the second board without crossing the other one.
            HStack(spacing: 8) {
                jack("OUT", .ampOutput)
                jack("IN", .ampInput)
            }

            ForEach(AmpPanel.knobs(for: mode), id: \.self) { parameter in
                Knob(
                    parameter: parameter,
                    value: sound.sound?[parameter] ?? 0,
                    image: Artwork.ampKnob,
                    size: mode == .bass ? 56 : 68,
                    onChange: { sound.send(.changed(parameter, $0)) }
                )
                .frame(maxWidth: .infinity)
            }

            if mode == .guitar { variationSwitch }

            VStack(alignment: .leading, spacing: 10) {
                Picker("Amp type", selection: Binding(
                    get: { sound.sound?[AmpPanel.type] ?? 0 },
                    set: { sound.send(.changed(AmpPanel.type, $0)) }
                )) {
                    ForEach(AmpPanel.types(for: mode), id: \.value) { Text($0.name).tag($0.value) }
                }
                .labelsHidden()
                if mode == .bass { shapePicker }
                Button(sound.isEdited || favorite == nil ? "Undo changes" : "Play my favorite") { presets.send(.reloadTapped) }
                    .disabled(!sound.isEdited && (favorite == nil || isPlayingFavorite))
                Button(isFavorite ? "Update favorite" : "Add to favorites") { keepSound() }
                    .disabled(isPlayingFavorite || presets.loading != nil)
            }
            .fixedSize()
        }
        .waiting(sound.isReading)
        .disabled(sound.sound == nil || sound.isReading || sound.isLookOnly)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .texture(skin.ampPanel)
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.2)) }
    }

    private func jack(_ label: String, _ end: CableEnd) -> some View {
        VStack(spacing: 6) {
            Text(label)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.overSkin)
            Artwork.ampJack
                .resizable()
                .scaledToFit()
                .frame(width: 40)
                .cableEnd(end)
        }
        .accessibilityHidden(true)
    }

    private var shapePicker: some View {
        Picker("Shape", selection: Binding(
            get: { sound.sound?[AmpPanel.shape] ?? 0 },
            set: { sound.send(.changed(AmpPanel.shape, $0)) }
        )) {
            Text("No shape").tag(0)
            ForEach(1...AmpPanel.shape.range.upperBound, id: \.self) { Text("Shape \($0)").tag($0) }
        }
        .labelsHidden()
    }

    private var variationSwitch: some View {
        let isOn = sound.sound?[AmpPanel.variation] == 1

        return Button {
            sound.send(.changed(AmpPanel.variation, isOn ? 0 : 1))
        } label: {
            VStack(spacing: 4) {
                (isOn ? Artwork.ampSwitchOn : Artwork.ampSwitchOff)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 56)
                Text("Variation")
                    .font(.system(size: 13, weight: .semibold))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Variation")
        .accessibilityValue(isOn ? "On" : "Off")
    }

    private var corners: some View {
        VStack {
            HStack {
                corner
                Spacer()
                corner.scaleEffect(x: -1)
            }
            Spacer()
            HStack {
                corner.scaleEffect(y: -1)
                Spacer()
                corner.scaleEffect(x: -1, y: -1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var corner: some View {
        Artwork.ampCorner
            .resizable()
            .scaledToFit()
            .frame(width: 60)
            .brightness(0.06)
    }

    private var isFavorite: Bool { presets.selected.map(presets.state.isFavorite) ?? false }

    private var favorite: Sound? { presets.selected.flatMap(presets.state.favoriteSound) }

    /// Loading the preset with the buttons on the amp brings the original, so having the star is not enough.
    private var isPlayingFavorite: Bool {
        guard let favorite, let playing = sound.sound else { return false }
        return favorite.soundsLike(playing)
    }

    private func keepSound() {
        guard let slot = presets.selected, let playing = sound.sound else { return }
        presets.send(.soundKept(slot, playing))
    }

    private var name: String {
        presets.selected.flatMap { presets.presets[id: $0]?.name } ?? sound.sound?.name ?? "…"
    }

    private var status: String {
        if let problem = presets.problem { return problem }
        if sound.isReading { return "Loading..." }
        if sound.isChangeLost { return "The amp didn't keep that change" }
        if sound.isEdited { return "Changed, not saved" }
        return isPlayingFavorite ? "Playing your favorite" : " "
    }
}

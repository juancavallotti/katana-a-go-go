#if os(iOS)
import ComposableArchitecture
import KatanaCore
import SwiftUI

/// A pedal up close. The same idea as `PedalEditorView`, with the room a phone has.
struct PhonePedalSheet: View {

    let pedal: Pedal
    let store: StoreOf<SoundFeature>

    @Environment(\.verticalSizeClass) private var height

    private var isLandscape: Bool { height == .compact }

    var body: some View {
        let sound = store.sound ?? Sound()
        let settings = pedal.settings(in: sound)
        //these go next to the pedal, there's always something to grab without scrolling.
        let beside = isLandscape ? settings.count : pedal.isWide ? 0 : min(settings.count, 4)

        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if store.isLookOnly {
                        Label("The controls are locked, so this is only to look at.", systemImage: "lock.fill")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    HStack(alignment: .top, spacing: 20) {
                        PedalView(
                            pedal: pedal,
                            sound: sound,
                            width: pedal.isWide ? (isLandscape ? 300 : 346) / Artwork.widePedalWidth : 152,
                            onChange: { store.send(.changed($0, $1)) }
                        )
                        if beside > 0 { grid(settings.prefix(beside), sound, columns: isLandscape ? 2 : 1) }
                    }
                    if beside < settings.count { grid(settings.dropFirst(beside), sound, columns: 2) }
                }
                .disabled(store.sound == nil || store.isReading || store.isLookOnly)
                .waiting(store.isReading)
                .padding(20)
            }
            .navigationTitle(pedal.name(in: sound.mode))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { switchButton(sound) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { store.send(.pedalClosed) }
                        .tint(.gray)
                }
            }
        }
        .presentationDetents(isLandscape ? [.large] : [.fraction(0.62), .large])
        .tint(.white)
    }

    private func switchButton(_ sound: Sound) -> some View {
        let isOn = sound[pedal.switchParameter] == 1
        return Button(isOn ? "On" : "Off") { store.send(.changed(pedal.switchParameter, isOn ? 0 : 1)) }
            .fontWeight(.semibold)
            .disabled(store.sound == nil || store.isReading || store.isLookOnly)
            .accessibilityLabel("\(pedal.name(in: sound.mode)) switch")
            .accessibilityValue(isOn ? "On" : "Off")
    }

    private func grid(_ settings: ArraySlice<SoundParameter>, _ sound: Sound, columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: columns), spacing: 14) {
            ForEach(settings, id: \.self) { parameter in
                PhoneSettingRow(parameter: parameter, value: sound[parameter]) { store.send(.changed(parameter, $0)) }
            }
        }
    }
}

/// The name and the value on top, and what moves it below.
private struct PhoneSettingRow: View {

    let parameter: SoundParameter
    let value: Int
    let onChange: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(parameter.name)
                Spacer(minLength: 4)
                if parameter.choices == nil {
                    Text(parameter.text(for: value))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .font(.footnote.weight(.semibold))
            .lineLimit(1)

            if let choices = parameter.choices {
                Picker(parameter.name, selection: Binding(get: { value }, set: { onChange($0) })) {
                    ForEach(Array(choices.enumerated()), id: \.offset) { Text($0.element).tag($0.offset) }
                    if !choices.indices.contains(value) { Text(parameter.text(for: value)).tag(value) }
                }
                .labelsHidden()
                .buttonStyle(.glass)
                .frame(height: 34)
            } else {
                Slider(
                    value: Binding(get: { Double(value) }, set: { onChange(Int($0.rounded())) }),
                    in: Double(parameter.range.lowerBound)...Double(parameter.range.upperBound)
                )
                .accessibilityLabel(parameter.name)
                .accessibilityValue(parameter.text(for: value))
                .frame(height: 34)
            }
        }
    }
}
#endif

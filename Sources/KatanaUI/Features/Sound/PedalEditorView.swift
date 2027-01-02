import ComposableArchitecture
import KatanaCore
import SwiftUI

/// A pedal up close: what kind it is, the pedal itself but bigger, and on the side everything it can do.
struct PedalEditorView: View {

    let pedal: Pedal
    let store: StoreOf<SoundFeature>

    @Environment(\.skin) private var skin

    var body: some View {
        let sound = store.sound ?? Sound()

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(spacing: 20) {
                    typePicker(sound)
                    PedalView(
                        pedal: pedal,
                        sound: sound,
                        //the wide ones have to fit in the same place.
                        width: pedal.isWide ? 330 / Artwork.widePedalWidth : 250,
                        onChange: { store.send(.changed($0, $1)) }
                    )
                }
                .padding(24)
                .frame(width: 380)
                .frame(maxHeight: .infinity)
                .texture(skin.pedalboard)

                Divider()

                Form {
                    ForEach(pedal.settings(in: sound), id: \.self) { parameter in
                        SettingRow(parameter: parameter, value: sound[parameter]) { store.send(.changed(parameter, $0)) }
                    }
                }
                .formStyle(.grouped)
            }
            .disabled(store.sound == nil || store.isReading || store.isLookOnly)
            .waiting(store.isReading)

            Divider()

            HStack {
                if store.isLookOnly {
                    Text("The controls are locked, so this is only to look at.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { store.send(.pedalClosed) }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .environment(\.colorScheme, .dark)
        #if os(macOS)
        .frame(width: 820, height: 580)
        #endif
    }

    @ViewBuilder
    private func typePicker(_ sound: Sound) -> some View {
        if let type = pedal.typeParameter {
            let types = pedal.types(for: sound.mode)
            Picker("Type", selection: Binding(
                get: { sound[type] },
                set: { store.send(.changed(type, $0)) }
            )) {
                ForEach(types, id: \.value) { Text($0.name).tag($0.value) }
                //a type we don't know still needs a line, without it the picker looks empty.
                if !types.contains(where: { $0.value == sound[type] }) {
                    Text("Type \(sound[type])").tag(sound[type])
                }
            }
            .controlSize(.large)
        }
    }
}

/// One line of the list: a menu for what has names, a slider for everything else.
private struct SettingRow: View {

    let parameter: SoundParameter
    let value: Int
    let onChange: (Int) -> Void

    var body: some View {
        if let choices = parameter.choices {
            Picker(parameter.name, selection: Binding(get: { value }, set: onChange)) {
                ForEach(Array(choices.enumerated()), id: \.offset) { Text($0.element).tag($0.offset) }
                if !choices.indices.contains(value) {
                    Text(parameter.text(for: value)).tag(value)
                }
            }
        } else {
            LabeledContent(parameter.name) {
                HStack {
                    Slider(
                        value: Binding(get: { Double(value) }, set: { onChange(Int($0.rounded())) }),
                        in: Double(parameter.range.lowerBound)...Double(parameter.range.upperBound)
                    )
                    .accessibilityLabel(parameter.name)
                    .accessibilityValue(parameter.text(for: value))
                    //for when the slider jumps over the one we want.
                    Stepper(parameter.name, value: Binding(get: { value }, set: onChange), in: parameter.range)
                        .labelsHidden()
                    Text(parameter.text(for: value))
                        .monospacedDigit()
                        .frame(width: 68, alignment: .trailing)
                }
            }
        }
    }
}

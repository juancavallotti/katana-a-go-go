import ComposableArchitecture
import SwiftUI

/// Goes in the toolbar: one click to hear the amp here, and the volume only shows up while we hear it.
struct MonitorControl: View {

    let store: StoreOf<MonitorFeature>
    let source: AmpClient.Source?

    var body: some View {
        HStack(spacing: 8) {
            Toggle("Speakers", systemImage: store.isOn ? "speaker.wave.2.fill" : "speaker.slash", isOn: Binding(
                get: { store.isOn },
                set: { isOn in
                    if isOn, let source { store.send(.turnedOn(source)) } else { store.send(.turnedOff) }
                }
            ))
            .toggleStyle(.button)
            .labelStyle(.titleAndIcon)
            .help(help)

            if store.isOn {
                Slider(value: Binding(get: { store.volume }, set: { store.send(.volumeChanged($0)) }), in: 0...1) {
                    Text("Volume of the speakers")
                }
                .labelsHidden()
                .tint(.primary)
                .controlSize(.small)
                .frame(width: 110)
                .padding(.trailing, 8)
                .accessibilityValue(store.volume.formatted(.percent.precision(.fractionLength(0))))
                .help("Volume of the speakers")
            }
        }
        .alert("I can't play the amp here", isPresented: Binding(
            get: { store.problem != nil },
            set: { if !$0 { store.send(.problemRead) } }
        )) {
            Button("OK") {}
        } message: {
            Text(store.problem ?? "")
        }
    }

    private var help: String {

        guard store.isOn else { return "Hear the amp through your speakers. It needs the USB cable." }
        guard let delay = store.delay else { return "Starting..." }

        let milliseconds = Int((delay * 1000).rounded())
        //from around here on it's hard to play in time, and it's almost always because of the bluetooth headphones.
        return milliseconds > 30
            ? "It arrives \(milliseconds) ms late, that's hard to play along with. Speakers with a cable are faster."
            : "It arrives about \(milliseconds) ms after you play."
    }
}

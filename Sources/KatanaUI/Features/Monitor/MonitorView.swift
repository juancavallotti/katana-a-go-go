import ComposableArchitecture
import SwiftUI

/// The button in the toolbar, with the switch and the volume inside.
struct MonitorButton: View {

    let store: StoreOf<MonitorFeature>
    let source: AmpClient.Source?

    @State private var isOpen = false

    var body: some View {
        Button("Speakers", systemImage: store.isOn ? "speaker.wave.2.fill" : "speaker.slash") { isOpen = true }
            .labelStyle(.titleAndIcon)
            .help("Hear the amp through this device")
            .popover(isPresented: $isOpen, arrowEdge: .bottom) {
                MonitorPanel(store: store, source: source)
                    .presentationCompactAdaptation(.popover)
            }
    }
}

private struct MonitorPanel: View {

    let store: StoreOf<MonitorFeature>
    let source: AmpClient.Source?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("Hear the amp here", isOn: Binding(
                get: { store.isOn },
                set: { isOn in
                    if isOn, let source { store.send(.turnedOn(source)) } else { store.send(.turnedOff) }
                }
            ))
            .toggleStyle(.switch)

            Slider(value: Binding(get: { store.volume }, set: { store.send(.volumeChanged($0)) }), in: 0...1) {
                Text("Volume")
            } minimumValueLabel: {
                Image(systemName: "speaker.fill")
            } maximumValueLabel: {
                Image(systemName: "speaker.wave.3.fill")
            }
            .labelsHidden()
            .accessibilityValue(store.volume.formatted(.percent.precision(.fractionLength(0))))

            Text(caption)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(width: 290)
        //it opens on top of the amp, and without this one we can't read it.
        .background(.background)
    }

    private var caption: String {

        if let problem = store.problem { return problem }
        guard store.isOn else { return "Plays the sound of the amp through your speakers. It needs the USB cable." }
        guard let delay = store.delay else { return "Starting..." }

        let milliseconds = Int((delay * 1000).rounded())
        //from around here on it's hard to play in time, and it's almost always because of the bluetooth headphones.
        return milliseconds > 30
            ? "It arrives \(milliseconds) ms late, that's hard to play along with. Speakers with a cable are faster."
            : "It arrives about \(milliseconds) ms after you play."
    }
}

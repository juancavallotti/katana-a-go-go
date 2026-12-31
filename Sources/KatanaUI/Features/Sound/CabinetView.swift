import ComposableArchitecture
import KatanaCore
import SwiftUI

/// The cabinet with a mic in front, at the end of the road.
struct CabinetView: View {

    let store: StoreOf<SoundFeature>

    var body: some View {
        VStack(spacing: 6) {
            //for now these are symbols, the real picture goes here when we have it.
            Image(systemName: "hifispeaker.fill")
                .font(.system(size: 64))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "music.mic")
                        .font(.system(size: 30))
                        .shadow(color: .black, radius: 3)
                        .offset(x: 14, y: 4)
                }
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            if let sound = store.sound, !SignalChain.cabinets(for: sound.mode).isEmpty {
                Picker("Cabinet", selection: Binding(
                    get: { sound[SignalChain.cabinet] },
                    set: { store.send(.changed(SignalChain.cabinet, $0)) }
                )) {
                    ForEach(SignalChain.cabinets(for: sound.mode), id: \.value) { Text($0.name).tag($0.value) }
                }
                .labelsHidden()
                .fixedSize()
                .disabled(store.isReading || store.isLookOnly)
            } else {
                Text("Cabinet")
                    .font(.system(size: 13, weight: .semibold))
            }
        }
        .frame(width: 140)
        .frame(maxHeight: .infinity)
        .texture(Artwork.ampPanel)
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.2)) }
    }
}

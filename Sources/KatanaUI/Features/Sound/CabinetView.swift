import ComposableArchitecture
import KatanaCore
import SwiftUI

/// The cabinet with a mic in front, at the end of the road.
struct CabinetView: View {

    let store: StoreOf<SoundFeature>

    @Environment(\.skin) private var skin

    var body: some View {
        VStack(spacing: 6) {
            skin.cabinet
                .resizable()
                .scaledToFit()
                //it's as dark as the amp, without this it gets lost.
                .brightness(0.08)
                .accessibilityHidden(true)

            if let sound = store.sound, !SignalChain.cabinets(for: sound.mode).isEmpty {
                Text("Cabinet")
                    .font(.system(size: 13, weight: .semibold))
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
                //the amp has nothing to set here, better to say it than to have people looking for the control.
                Text("The cabinet can only be changed in guitar mode")
                    .font(.system(size: 12))
                    .foregroundStyle(.overSkin)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(10)
        .frame(width: 170)
        .frame(maxHeight: .infinity)
        .texture(skin.ampPanel)
        .clipShape(.rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.2)) }
    }
}

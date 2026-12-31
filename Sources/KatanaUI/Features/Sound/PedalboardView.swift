import ComposableArchitecture
import KatanaCore
import SwiftUI

struct PedalboardView: View {

    let store: StoreOf<SoundFeature>

    private static let spacing: CGFloat = 14

    private var mode: InstrumentMode { store.sound?.mode ?? .guitar }

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.horizontal) {
                HStack(spacing: Self.spacing) {
                    ForEach(Pedal.board(for: mode)) { pedal in
                        PedalView(
                            pedal: pedal,
                            sound: store.sound ?? Sound(),
                            width: pedalWidth(in: geometry.size),
                            onChange: { store.send(.changed($0, $1)) }
                        )
                        //not on the scroll view, looking at all the pedals is always fine.
                        .disabled(store.sound == nil || store.isReading || store.isLookOnly)
                    }
                }
                .padding(Self.spacing)
                .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
        .texture(Artwork.pedalboard)
    }

    /// As big as they fit, but never so small that the knobs are hard to grab. On a small screen they scroll.
    private func pedalWidth(in size: CGSize) -> CGFloat {
        let count = CGFloat(Pedal.board(for: mode).count)
        let byWidth = (size.width - Self.spacing * (count + 1)) / count
        let byHeight = (size.height - Self.spacing * 2) * Artwork.pedalBodyRatio
        return min(max(min(byWidth, byHeight), 120), 240)
    }
}

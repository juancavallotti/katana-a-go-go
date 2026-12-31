import ComposableArchitecture
import KatanaCore
import SwiftUI

struct PedalboardView: View {

    let store: StoreOf<SoundFeature>

    private static let spacing: CGFloat = 14

    private static let ampWidth: CGFloat = 52

    private var mode: InstrumentMode { store.sound?.mode ?? .guitar }

    /// Without a known order the pedals still go on the floor, only the amp is not between them.
    private var stages: [SignalChain.Stage] {
        store.sound.flatMap(SignalChain.stages) ?? Pedal.board(for: mode).map { .pedal($0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            chainBar
            board
        }
        .texture(Artwork.pedalboard)
    }

    private var chainBar: some View {
        HStack(spacing: 10) {
            if let sound = store.sound {
                let chains = SignalChain.chains(for: mode)
                if chains.isEmpty {
                    //the raw number, the BOSS app could be naming them in another way.
                    Text("I don't know the order of this chain yet, the amp calls it number \(sound[SignalChain.chain])")
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Chain", selection: Binding(
                        get: { sound[SignalChain.chain] },
                        set: { store.send(.changed(SignalChain.chain, $0)) }
                    )) {
                        ForEach(chains, id: \.value) { Text($0.name).tag($0.value) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .disabled(store.isReading || store.isLookOnly)
                }
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, minHeight: 28)
        .padding(.top, 8)
    }

    private var board: some View {
        GeometryReader { geometry in
            ScrollView(.horizontal) {
                HStack(spacing: Self.spacing) {
                    ForEach(stages) { stage in
                        switch stage {
                        case let .pedal(pedal):
                            PedalView(
                                pedal: pedal,
                                sound: store.sound ?? Sound(),
                                width: pedalWidth(in: geometry.size),
                                onChange: { store.send(.changed($0, $1)) }
                            )
                            //not on the scroll view, looking at all the pedals is always fine.
                            .disabled(store.sound == nil || store.isReading || store.isLookOnly)
                        case .amp:
                            amp
                        }
                    }
                }
                .padding(Self.spacing)
                .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                .animation(.default, value: stages)
                .waiting(store.isReading)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }

    /// The amp is upstairs, this only marks where it goes between the pedals.
    private var amp: some View {
        VStack(spacing: 4) {
            Image(systemName: "chevron.right")
            Text("AMP")
        }
        .font(.system(size: 13, weight: .heavy))
        .foregroundStyle(.white)
        .frame(width: Self.ampWidth, height: 72)
        .texture(Artwork.ampCovering)
        .clipShape(.rect(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.3)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Amp")
    }

    /// The wide ones don't count, with them everything else would get too small to use. For now they make it scroll.
    ///
    /// As big as they fit, but never so small that the knobs are hard to grab. On a small screen they scroll.
    private func pedalWidth(in size: CGSize) -> CGFloat {
        let count = CGFloat(Pedal.board(for: mode).filter { !$0.isWide }.count)
        let ampSpace = stages.contains(.amp) ? Self.ampWidth + Self.spacing : 0
        let byWidth = (size.width - ampSpace - Self.spacing * (count + 1)) / count
        let byHeight = (size.height - Self.spacing * 2) * Artwork.pedalBodyRatio
        return min(max(min(byWidth, byHeight), 120), 240)
    }
}

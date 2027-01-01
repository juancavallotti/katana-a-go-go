import ComposableArchitecture
import KatanaCore
import SwiftUI

/// The floor: one board with what goes before the amp, and under it another one with what goes after.
struct PedalboardsView: View {

    let store: StoreOf<SoundFeature>

    @Environment(\.skin) private var skin

    private static let headerHeight: CGFloat = 34

    private var mode: InstrumentMode { store.sound?.mode ?? .guitar }

    var body: some View {
        GeometryReader { geometry in
            if let boards = store.sound.flatMap(SignalChain.boards) {
                let size = CGSize(width: geometry.size.width, height: geometry.size.height / 2)
                //the same size on both, a pedal shouldn't shrink because it moved to the other side of the amp.
                let width = pedalWidth(for: [boards.before, boards.after], in: size)

                VStack(spacing: 0) {
                    //right to left like on a real one, it ends close to the input of the amp.
                    board(boards.before.reversed(), .beforeTheAmp, pedalWidth: width) {
                        title("← Before the amp")
                        chainPicker
                    }
                    Rectangle()
                        .fill(.black.opacity(0.7))
                        .frame(height: 2)
                    board(boards.after, .afterTheAmp, pedalWidth: width) {
                        title("After the amp →")
                    }
                }
            } else {
                //without knowing the order there's nothing to connect, but the pedals still go on the floor.
                let pedals = Pedal.board(for: mode)
                let rows = [pedals.filter { !$0.isWide }, pedals.filter(\.isWide)]
                let width = pedalWidth(for: rows, in: CGSize(width: geometry.size.width, height: geometry.size.height / 2))

                VStack(spacing: 0) {
                    board(rows[0], nil, pedalWidth: width) {
                        if let sound = store.sound {
                            //the raw number, the BOSS app could be naming them in another way.
                            Text("I don't know the order of this chain yet, the amp calls it number \(sound[SignalChain.chain])")
                                .foregroundStyle(.overSkin)
                        }
                    }
                    board(rows[1], nil, pedalWidth: width) { EmptyView() }
                }
            }
        }
        .texture(skin.pedalboard)
        .sheet(item: Binding(
            get: { store.openPedal },
            set: { if $0 == nil { store.send(.pedalClosed) } }
        )) {
            PedalEditorView(pedal: $0, store: store)
        }
    }

    private func board(
        _ pedals: [Pedal],
        _ route: CableRoute?,
        pedalWidth: CGFloat,
        @ViewBuilder header: () -> some View
    ) -> some View {
        HStack(spacing: 0) {
            if let route { AmpSide(end: route.ampSide, headerHeight: Self.headerHeight) }
            VStack(spacing: 0) {
                ZStack(content: header)
                    .font(.callout)
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.headerHeight)
                row(pedals, route, pedalWidth: pedalWidth)
            }
            if let route { FarSide(route: route, headerHeight: Self.headerHeight) }
        }
    }

    private func row(_ pedals: [Pedal], _ route: CableRoute?, pedalWidth: CGFloat) -> some View {
        GeometryReader { geometry in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    //these two stretch, so the pedals stay in the middle and the cable always gets to them.
                    PatchCable(color: route?.color, hasPlugAtStart: false)
                        .frame(minWidth: Self.gap, maxWidth: .infinity)
                    ForEach(pedals) { pedal in
                        PedalView(
                            pedal: pedal,
                            sound: store.sound ?? Sound(),
                            width: pedalWidth,
                            onChange: { store.send(.changed($0, $1)) },
                            onOpen: { store.send(.pedalOpened(pedal)) }
                        )
                        //not on the scroll view, looking at all the pedals is always fine.
                        .disabled(store.sound == nil || store.isReading || store.isLookOnly)
                        .waiting(store.isReading)

                        if pedal != pedals.last {
                            PatchCable(color: route?.color)
                                .frame(width: Self.gap)
                        }
                    }
                    PatchCable(color: route?.color, hasPlugAtEnd: false)
                        .frame(minWidth: Self.gap, maxWidth: .infinity)
                }
                .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                .animation(.default, value: pedals)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .fontWeight(.semibold)
            .foregroundStyle(.overSkin)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Self.gap)
    }

    @ViewBuilder
    private var chainPicker: some View {
        if let sound = store.sound {
            Picker("Chain", selection: Binding(
                get: { sound[SignalChain.chain] },
                set: { store.send(.changed(SignalChain.chain, $0)) }
            )) {
                ForEach(SignalChain.chains(for: mode), id: \.value) { Text($0.name).tag($0.value) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .disabled(store.isReading || store.isLookOnly)
        }
    }

    /// Room between pedals for two plugs and a bit of cable.
    private static let gap: CGFloat = 38

    /// As big as they fit, but never so small that the knobs are hard to grab. The board that doesn't fit scrolls.
    private func pedalWidth(for boards: [[Pedal]], in size: CGSize) -> CGFloat {
        let widest = boards.map { board -> CGFloat in
            let units = board.reduce(0) { $0 + ($1.isWide ? Artwork.widePedalWidth : 1) }
            return (size.width - CableRoute.gutter * 2 - Self.gap * CGFloat(board.count + 1)) / max(units, 1)
        }
        let byHeight = (size.height - Self.headerHeight - 20) * Artwork.pedalBodyRatio
        return min(max(widest.min() ?? 0, 120), byHeight, 240)
    }
}

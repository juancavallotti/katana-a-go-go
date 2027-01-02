#if os(iOS)
import ComposableArchitecture
import KatanaCore
import SwiftUI

/// One of the two pedalboards, it fills a page.
struct BoardPage: View {

    let store: StoreOf<SoundFeature>
    let route: CableRoute
    let layout: PhoneLayout

    @Environment(\.skin) private var skin

    private static let titleHeight: CGFloat = 36

    var body: some View {
        let sound = store.sound ?? Sound()
        let boards = store.sound.flatMap(SignalChain.boards)
        let board = BoardLayout(
            pedals: boards.map { route == .beforeTheAmp ? $0.before : $0.after } ?? Self.pedalsWithoutOrder(sound.mode, route),
            route: route,
            area: area,
            pageWidth: layout.size.width,
            ampEdge: layout.ampEdge,
            isLandscape: layout.isLandscape
        )

        ZStack(alignment: .topLeading) {
            Color.clear
            title(knowsTheOrder: boards != nil)

            if boards != nil { cable(board) }

            ForEach(board.spots) { spot in
                PocketPedalView(
                    pedal: spot.pedal,
                    sound: sound,
                    size: spot.frame.size,
                    isLocked: store.sound == nil || store.isReading || store.isLookOnly,
                    onOpen: { store.send(.pedalOpened(spot.pedal)) },
                    onStomp: {
                        let stomp = spot.pedal.switchParameter
                        store.send(.changed(stomp, sound[stomp] == 1 ? 0 : 1))
                    }
                )
                .waiting(store.isReading)
                .position(x: spot.frame.midX, y: spot.frame.midY)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .texture(skin.pedalboard)
        .animation(.default, value: board.spots)
    }

    /// Under the title, and above the cable that goes to the amp.
    private var area: CGRect {
        let top = layout.content.minY + Self.titleHeight + 8
        return CGRect(
            x: layout.content.minX, y: top, width: layout.content.width,
            height: layout.content.maxY - top - (layout.isLandscape ? 24 : 0)
        )
    }

    private func title(knowsTheOrder: Bool) -> some View {
        HStack {
            Text(knowsTheOrder ? (route == .beforeTheAmp ? "Before the amp" : "After the amp") : "Pedals")
                .font(.headline)
            Spacer(minLength: 12)
            chain
        }
        .frame(width: layout.content.width, height: Self.titleHeight)
        .offset(x: layout.content.minX, y: layout.content.minY)
    }

    @ViewBuilder
    private var chain: some View {
        if let sound = store.sound {
            let chains = SignalChain.chains(for: sound.mode)
            if chains.isEmpty {
                //the raw number, the BOSS app could be naming them in another way.
                Text("I don't know the order of chain \(sound[SignalChain.chain]) yet")
                    .font(.caption)
                    .foregroundStyle(.overSkin)
            } else {
                let picker = Picker("Chain", selection: Binding(
                    get: { sound[SignalChain.chain] },
                    set: { store.send(.changed(SignalChain.chain, $0)) }
                )) {
                    ForEach(chains, id: \.value) { Text($0.name).tag($0.value) }
                }
                //the seven of the guitar don't fit side by side on a phone.
                Group {
                    if chains.count > 2 { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
                }
                .fixedSize()
                .disabled(store.isReading || store.isLookOnly)
            }
        }
    }

    private func cable(_ board: BoardLayout) -> some View {
        ZStack(alignment: .topLeading) {
            Cable(color: route.color) { $0 = board.cable }
            ForEach(Array(board.plugs.enumerated()), id: \.offset) { _, plug in
                Artwork.cablePlug
                    .resizable()
                    .frame(width: BoardLayout.plug.width, height: BoardLayout.plug.height)
                    .scaleEffect(x: plug.isFlipped ? -1 : 1)
                    .position(plug.center)
            }
            Image(systemName: route.farSymbol)
                .font(.system(size: 15))
                .foregroundStyle(.overSkin)
                .position(x: board.farEnd.x == 0 ? 15 : board.farEnd.x - 15, y: board.farEnd.y + 24)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Without knowing the order there's nothing to connect, but the pedals still have to be somewhere.
    private static func pedalsWithoutOrder(_ mode: InstrumentMode, _ route: CableRoute) -> [Pedal] {
        let second: [Pedal] = [.delay1, .delay2, .reverb, .eq2]
        let first = Pedal.board(for: mode).filter { !second.contains($0) }
        //the layout wants the wide ones next to the amp.
        return route == .beforeTheAmp ? first.filter { !$0.isWide } + first.filter(\.isWide) : [.eq2, .delay1, .delay2, .reverb]
    }
}
#endif

#if os(iOS)
import ComposableArchitecture
import KatanaCore
import KatanaMIDI
import SwiftUI

/// The whole app on a phone: three pages to swipe, with the amp in the middle and a pedalboard on each side.
public struct KatanaPhoneView: View {

    enum Page: String, CaseIterable, Identifiable {
        case firstBoard = "Board 1"
        case amp = "Amp"
        case secondBoard = "Board 2"

        var id: Self { self }
        var index: Int { Self.allCases.firstIndex(of: self)! }
    }

    @State private var store = Store(initialState: AppFeature.State()) { AppFeature() }
    @State private var page: Page? = .amp
    @State private var isShowingPresets = false
    @State private var isShowingMore = false
    @State private var isPairing = false
    @State private var isAskingToUnlock = false

    private let firstSource: AmpClient.Source

    /// Give it a simulated mode to start with the amp that lives in memory, good for the simulator.
    public init(simulated mode: InstrumentMode? = nil) {
        firstSource = mode.map { .simulated($0) } ?? .hardware
        MIDIWatcher.start()
    }

    private var presets: StoreOf<PresetsFeature> { store.scope(state: \.presets, action: \.presets) }
    private var sound: StoreOf<SoundFeature> { store.scope(state: \.sound, action: \.sound) }

    public var body: some View {
        GeometryReader { geometry in
            if store.isConnected {
                let layout = PhoneLayout(geometry, isLocked: store.isLookOnly)
                pages(layout)
                if layout.isLandscape { sidewaysBars } else { uprightBars }
            } else {
                waiting(PhoneLayout(geometry, isLocked: false))
            }
        }
        .background(.black)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .tint(.white)
        .statusBarHidden(false)
        .sheet(isPresented: $isShowingPresets) { PhonePresetsSheet(presets: presets, sound: sound) }
        .sheet(isPresented: $isShowingMore) { PhoneMoreSheet(store: store) }
        .sheet(isPresented: $isPairing) { NavigationStack { BluetoothPairing() } }
        .sheet(item: $store.scope(state: \.tuner, action: \.tuner)) { PhoneTunerSheet(store: $0, isLookOnly: store.isLookOnly) }
        .sheet(item: Binding(get: { sound.openPedal }, set: { if $0 == nil { sound.send(.pedalClosed) } })) {
            PhonePedalSheet(pedal: $0, store: sound)
        }
        .modeHelp(store)
        .environment(\.skin, Skin(mode: store.mode))
        //once the amp is here there's nothing left to pair.
        .onChange(of: store.isConnected) { if $1 { isPairing = false } }
        .task { store.send(.connectTapped(firstSource)) }
    }

    // MARK: - The pages

    private func pages(_ layout: PhoneLayout) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                BoardPage(store: sound, route: .beforeTheAmp, layout: layout).id(Page.firstBoard)
                AmpPage(presets: presets, sound: sound, layout: layout, onModeTapped: { store.send(.modeTapped) }).id(Page.amp)
                BoardPage(store: sound, route: .afterTheAmp, layout: layout).id(Page.secondBoard)
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        //the position alone doesn't count for the first time, so we say it as how far to the right it is.
        .defaultScrollAnchor(UnitPoint(x: CGFloat((page ?? .amp).index) / 2, y: 0.5), for: .initialOffset)
        .scrollIndicators(.hidden)
        .ignoresSafeArea()
        //when the phone turns, the pages change their width but the scroll stays where it was, between two of them. And if
        //one was moving it even keeps the sides of the screen that it shouldn't. A new scroll has none of these problems.
        .id(layout.isLandscape)
        .overlay {
            if let problem = store.sound.problem {
                ContentUnavailableView {
                    Label("I couldn't read the sound", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(problem)
                } actions: {
                    Button("Try again") { store.send(.sound(.read)) }.buttonStyle(.glass)
                }
                .background(.regularMaterial)
                .ignoresSafeArea()
            }
        }
    }

    // MARK: - What stays on top of them

    private var uprightBars: some View {
        VStack(spacing: 8) {
            HStack(spacing: 0) { presetButtons }
                .frame(height: PhoneLayout.barHeight)
                .padding(.horizontal, 4)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
            if store.isLookOnly {
                HStack {
                    Label("Look only", systemImage: "lock.fill")
                    Spacer()
                    Button("Unlock controls") { isAskingToUnlock = true }
                    .unlockDialog(isPresented: $isAskingToUnlock) { store.send(.unlockTapped) }
                }
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(height: PhoneLayout.lockHeight)
                .glassEffect(.regular, in: .capsule)
            }
            Spacer()
            HStack(spacing: 4) { tabs }
                .padding(4)
                .frame(height: PhoneLayout.tabsHeight)
                .glassEffect(.regular, in: .rect(cornerRadius: 18))
                .padding(.horizontal, 10)
        }
        .padding(.horizontal, 10)
        .padding(.top, 2)
    }

    private var sidewaysBars: some View {
        VStack {
            HStack(spacing: 0) {
                presetButtons
                if store.isLookOnly {
                    barButton("Unlock controls", "lock.fill") { isAskingToUnlock = true }
                    .unlockDialog(isPresented: $isAskingToUnlock) { store.send(.unlockTapped) }
                }
                HStack(spacing: 4) { tabs }
                    .padding(.vertical, 4)
                    .padding(.leading, 10)
                    .frame(maxWidth: 330)
            }
            .frame(height: PhoneLayout.barHeight)
            .padding(.horizontal, 4)
            .glassEffect(.regular, in: .rect(cornerRadius: 18))
            Spacer()
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var presetButtons: some View {
        barButton("Previous preset", "chevron.left") { store.send(.presets(.previousTapped)) }
            .disabled(store.isLookOnly)

        Button { isShowingPresets = true } label: {
            VStack(spacing: 0) {
                Text(presetName)
                    .font(.headline)
                    .minimumScaleFactor(0.7)
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .minimumScaleFactor(0.7)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(presetName), \(status)")
        .accessibilityHint("Shows all the presets")

        barButton("Next preset", "chevron.right") { store.send(.presets(.nextTapped)) }
            .disabled(store.isLookOnly)
        let isFavorite = store.presets.selected.map(store.presets.isFavorite) ?? false
        barButton(isFavorite ? "Remove from favorites" : "Add to favorites", isFavorite ? "star.fill" : "star") {
            if let slot = store.presets.selected { store.send(.presets(.favoriteTapped(slot))) }
        }
        barButton("Tuner", "tuningfork") { store.send(.tunerTapped) }
        barButton("More", "ellipsis") { isShowingMore = true }
    }

    private func barButton(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 42, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }

    private var tabs: some View {
        ForEach(Page.allCases) { tab in
            Button { withAnimation(.snappy) { page = tab } } label: {
                Text(tab.rawValue)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white.opacity(page == tab ? 0.22 : 0), in: .rect(cornerRadius: 14))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(page == tab ? .isSelected : [])
        }
    }

    private var presetName: String {
        store.presets.selected.flatMap { store.presets.presets[id: $0]?.name } ?? store.sound.sound?.name ?? "…"
    }

    private var status: String {
        if let problem = store.presets.problem { return problem }
        let slot = store.presets.selected?.label ?? "–"
        if store.sound.isReading { return "\(slot) · Loading..." }
        if store.sound.isChangeLost { return "The amp didn't keep that change" }
        return store.sound.isEdited ? "\(slot) · Changed" : slot
    }

    // MARK: - Without an amp

    /// The same amp in the same place, only with the lights off. When it connects it turns on right there.
    private func waiting(_ layout: PhoneLayout) -> some View {
        ZStack {
            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    if isLooking { ProgressView().controlSize(.small) }
                    Text(waitingStatus).font(.headline)
                }
                waitingButton
                    .font(.body.weight(.semibold))
                    .buttonStyle(.glass)
                    .controlSize(.large)
                Text("Not an official app. It's not made or supported by BOSS or Roland.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: 330)
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            barButton("More", "ellipsis") { isShowingMore = true }
                .glassEffect(.regular, in: .circle)
                .padding(.trailing, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        //it takes the whole screen, so if it wasn't in the background it would push the rest to a side.
        .background {
            AmpPage(presets: presets, sound: sound, layout: layout)
                .overlay(.black.opacity(0.65))
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Something is wrong with an amp that is there. When there's none we just keep looking, that's not a problem.
    private var connectionProblem: String? {
        guard case let .disconnected(reason?) = store.connection, MIDIWatcher.seesAKatana else { return nil }
        return reason
    }

    private var isLooking: Bool { store.source != nil && connectionProblem == nil }

    private var waitingStatus: String {
        if let connectionProblem { return connectionProblem }
        return isLooking ? "Looking for the Katana..." : "Disconnected"
    }

    @ViewBuilder
    private var waitingButton: some View {
        if isLooking {
            Button("Pair over Bluetooth") { isPairing = true }
        } else {
            Button(connectionProblem == nil ? "Connect" : "Try again") { store.send(.connectTapped(.hardware)) }
        }
    }
}
#endif

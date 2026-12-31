import ComposableArchitecture
import Foundation
import KatanaCore

/// The preset list: loading them, following what the amp does, and remembering the favorites.
@Reducer
struct PresetsFeature {

    struct Preset: Equatable, Identifiable, Sendable {
        let slot: PresetSlot
        //nil until we read it from the amp.
        var name: String?

        var id: PresetSlot { slot }
    }

    @ObservableState
    struct State: Equatable {

        /// Guitar or bass, nil until we know. Each one has its own presets and favorites.
        var mode: InstrumentMode?
        var presets = IdentifiedArray(uniqueElements: PresetSlot.all.map { Preset(slot: $0) })
        var current: PresetSlot?
        /// The one we asked for while the amp makes up its mind.
        var loading: PresetSlot?
        var showsOnlyFavorites = false
        var problem: String?
        var isLookOnly = false

        //favorites live in the app, the amp has no idea about them.
        @Shared(.favoritePresets) var favorites: Set<Int> = []
        /// How each favorite sounded when it got the star. The ones we never heard only have the star.
        @Shared(.favoriteSounds) var favoriteSounds: [Int: Sound] = [:]

        /// We highlight what was asked for right away, otherwise the app feels slow.
        var selected: PresetSlot? { loading ?? current }

        var visiblePresets: [Preset] {
            showsOnlyFavorites ? presets.filter { isFavorite($0.slot) } : Array(presets)
        }

        func isFavorite(_ slot: PresetSlot) -> Bool { favorites.contains(memory(of: slot)) }

        /// Nil when it's not a favorite, or when we only have the star.
        func favoriteSound(of slot: PresetSlot) -> Sound? {
            isFavorite(slot) ? favoriteSounds[memory(of: slot)] : nil
        }

        func memory(of slot: PresetSlot) -> Int { (mode ?? .guitar).memory(of: slot) }
    }

    enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case ampFound(InstrumentMode)
        case ampLeft
        case nameRead(PresetSlot, String)
        case ampIsOn(PresetSlot?)
        case presetTapped(PresetSlot)
        case reloadTapped
        case nextTapped
        case previousTapped
        case favoriteTapped(PresetSlot)
        case soundKept(PresetSlot, Sound)
        case loadFinished(PresetSlot)
        case loadFailed(String)
    }

    private enum CancelID { case names, load }

    @Dependency(\.ampClient) var ampClient

    var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case let .ampFound(mode):
                state.mode = mode
                state.problem = nil
                return .merge(readCurrent(), readNames(in: mode))

            case .ampLeft:
                //whatever comes back may be in the other mode, so the names go too.
                state.presets = State().presets
                state.mode = nil
                state.current = nil
                state.loading = nil
                return .merge(.cancel(id: CancelID.names), .cancel(id: CancelID.load))

            case let .nameRead(slot, name):
                state.presets[id: slot]?.name = name
                return .none

            case let .ampIsOn(slot):
                //while a change is in progress the amp may still report the old one, we don't want to jump back and forth.
                guard state.loading == nil || state.loading == slot else { return .none }
                state.current = slot
                return .none

            case let .presetTapped(slot):
                guard slot != state.selected else { return .none }
                return load(slot, &state)

            case .reloadTapped:
                //loading the same one again is how we throw away the changes.
                return state.selected.map { load($0, &state) } ?? .none

            case .nextTapped:
                return step(by: 1, &state)

            case .previousTapped:
                return step(by: -1, &state)

            case let .favoriteTapped(slot):
                //the sound stays even without the star, so a tap by mistake doesn't lose a tone.
                let memory = state.memory(of: slot)
                state.$favorites.withLock { favorites in
                    if favorites.remove(memory) == nil { favorites.insert(memory) }
                }
                return .none

            case let .soundKept(slot, sound):
                let memory = state.memory(of: slot)
                state.$favorites.withLock { _ = $0.insert(memory) }
                state.$favoriteSounds.withLock { $0[memory] = sound }
                return .none

            case let .loadFinished(slot):
                state.current = slot
                state.loading = nil
                return .none

            case let .loadFailed(problem):
                state.loading = nil
                state.problem = problem
                return readCurrent()
            }
        }
    }

    private func load(_ slot: PresetSlot, _ state: inout State) -> Effect<Action> {

        guard !state.isLookOnly else { return .none }

        state.loading = slot
        state.problem = nil

        return .run { [favorite = state.favoriteSound(of: slot)] send in
            try await ampClient.loadPreset(slot)
            if let favorite { try await ampClient.play(favorite) }
            await send(.loadFinished(slot))
        } catch: { error, send in
            await send(.loadFailed(error.localizedDescription))
        }
        //if somebody is flipping through presets, only the last one matters.
        .cancellable(id: CancelID.load, cancelInFlight: true)
    }

    /// Moves through what's on the list, so with the favorites filter on this jumps between favorites.
    private func step(by offset: Int, _ state: inout State) -> Effect<Action> {

        let slots = state.visiblePresets.map(\.slot)
        guard !slots.isEmpty else { return .none }

        let ret: PresetSlot
        if let selected = state.selected, let index = slots.firstIndex(of: selected) {
            ret = slots[(index + offset + slots.count) % slots.count]
        } else {
            ret = offset > 0 ? slots[0] : slots[slots.count - 1]
        }

        guard ret != state.selected else { return .none }
        return load(ret, &state)
    }

    private func readCurrent() -> Effect<Action> {
        .run { send in
            await send(.ampIsOn(try await ampClient.currentSlot()))
        } catch: { error, send in
            //the names are still useful without knowing where we are, so this is not the end of the world.
        }
    }

    private func readNames(in mode: InstrumentMode) -> Effect<Action> {
        .run { send in
            var missing = PresetSlot.all
            //the amp ignores us for a while if somebody changes the preset, so what we miss gets a second chance.
            for _ in 0..<2 {
                for slot in missing {
                    guard let name = try? await ampClient.presetName(slot, mode) else { continue }
                    await send(.nameRead(slot, name))
                    missing.removeAll { $0 == slot }
                }
            }
        }
        .cancellable(id: CancelID.names, cancelInFlight: true)
    }
}

extension SharedKey where Self == FileStorageKey<Set<Int>> {

    static var favoritePresets: Self {
        .fileStorage(.applicationSupportDirectory.appending(components: "KatanaAGoGo", "favorite-presets.json"))
    }
}

extension SharedKey where Self == FileStorageKey<[Int: Sound]> {

    static var favoriteSounds: Self {
        .fileStorage(.applicationSupportDirectory.appending(components: "KatanaAGoGo", "favorite-sounds.json"))
    }
}

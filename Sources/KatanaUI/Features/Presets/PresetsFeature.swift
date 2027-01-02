import ComposableArchitecture
import Foundation
import KatanaCore

/// The list of sounds: the presets of the amp and the ones we keep in the app. It loads them and follows what the amp does.
@Reducer
struct PresetsFeature {

    struct Preset: Equatable, Identifiable, Sendable {
        let slot: PresetSlot
        //nil until we read it from the amp.
        var name: String?

        var id: PresetSlot { slot }
    }

    /// Something to play: a preset of the amp, or one of the sounds that live in the app.
    enum Tone: Hashable, Sendable {
        case preset(PresetSlot)
        case mine(SavedSound.ID)
    }

    enum Filter: String, CaseIterable, Sendable {
        case all = "All"
        case amp = "Amp"
        case mine = "Mine"
        case favorites = "Favorites"
    }

    @ObservableState
    struct State: Equatable {

        /// Guitar or bass, nil until we know. Each one has its own presets and sounds.
        var mode: InstrumentMode?
        var presets = IdentifiedArray(uniqueElements: PresetSlot.all.map { Preset(slot: $0) })
        /// The memory the amp is on. It stays the same while we play one of our sounds, the amp has no idea about those.
        var current: PresetSlot?
        /// The sound of ours that's on top of it.
        var playing: SavedSound.ID?
        /// The one we asked for while the amp makes up its mind.
        var loading: Tone?
        var filter = Filter.all
        var search = ""
        /// While somebody types, the arrows are for the text.
        var isSearching = false
        var problem: String?
        var isLookOnly = false

        @Shared(.soundLibrary) var library = SoundLibrary()
        /// The presets with a star. Only the star, a preset always sounds like the amp has it.
        @Shared(.favoritePresets) var favorites: Set<Int> = []
        /// From before the library, we only read them to bring them there.
        @SharedReader(.favoriteSounds) var oldFavoriteSounds: [Int: Sound] = [:]

        /// We highlight what was asked for right away, otherwise the app feels slow.
        var selected: Tone? { loading ?? playing.map(Tone.mine) ?? current.map(Tone.preset) }

        var selectedName: String? { selected.flatMap(name) }

        /// "A-5", or where it comes from when it's one of ours.
        var selectedLabel: String? {
            switch selected {
            case let .preset(slot): slot.label
            case .mine: "My sounds"
            case nil: nil
            }
        }

        func name(of tone: Tone) -> String? {
            switch tone {
            case let .preset(slot): presets[id: slot]?.name
            case let .mine(id): library[id]?.name
            }
        }

        var visibleBanks: [Bank] {
            guard filter != .mine else { return [] }
            //somebody looking for "A-5" wants that one, and not every name with a 5 in it.
            let wanted = PresetSlot(label: search)
            return PresetSlot.banks.map { name in
                Bank(name: name, presets: presets.filter {
                    $0.slot.bank == name && (filter != .favorites || isFavorite(.preset($0.slot)))
                        && ($0.slot == wanted || matches([$0.name ?? "", "Bank \(name)"]))
                })
            }
            .filter { !$0.presets.isEmpty }
        }

        /// In the same order as the list, one bank after the other.
        var visiblePresets: [Preset] { visibleBanks.flatMap(\.presets) }

        var visibleSounds: [SavedSound] {
            guard filter != .amp, let mode else { return [] }
            return library.sounds(for: mode).filter { (filter != .favorites || $0.isFavorite) && matches([$0.name]) }
        }

        private func matches(_ texts: [String]) -> Bool {
            let wanted = search.trimmingCharacters(in: .whitespaces)
            return wanted.isEmpty || texts.contains { $0.localizedStandardContains(wanted) }
        }

        func isFavorite(_ tone: Tone) -> Bool {
            switch tone {
            case let .preset(slot): favorites.contains(memory(of: slot))
            case let .mine(id): library[id]?.isFavorite == true
            }
        }

        func memory(of slot: PresetSlot) -> Int { (mode ?? .guitar).memory(of: slot) }
    }

    struct Bank: Equatable, Identifiable {
        let name: String
        let presets: [Preset]

        var id: String { name }
    }

    enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case ampFound(InstrumentMode)
        case ampLeft
        case nameRead(PresetSlot, String)
        case ampIsOn(PresetSlot?)
        case tapped(Tone)
        case reloadTapped
        case nextTapped
        case previousTapped
        case favoriteTapped(Tone)
        /// Keeps a sound as a new one.
        case saved(name: String, Sound)
        /// Keeps it in the one that's playing, in place of what it had.
        case updated(Sound)
        case renamed(SavedSound.ID, String)
        case deleted(SavedSound.ID)
        case playingSoundDeleted
        case loadFinished(Tone)
        case loadFailed(String)
    }

    private enum CancelID { case names, load }

    @Dependency(\.ampClient) var ampClient
    @Dependency(\.uuid) var uuid

    var body: some ReducerOf<Self> {
        BindingReducer()
        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case let .ampFound(mode):
                state.mode = mode
                state.problem = nil
                if !state.library.hasOldFavorites {
                    let (sounds, starred) = (state.oldFavoriteSounds, state.favorites)
                    state.$library.withLock { $0.bringOldFavorites(sounds, starred: starred) { uuid() } }
                }
                return .merge(readCurrent(), readNames(in: mode))

            case .ampLeft:
                //whatever comes back may be in the other mode, so the names go too.
                state.presets = State().presets
                state.mode = nil
                state.current = nil
                state.playing = nil
                state.loading = nil
                return .merge(.cancel(id: CancelID.names), .cancel(id: CancelID.load))

            case let .nameRead(slot, name):
                state.presets[id: slot]?.name = name
                return .none

            case let .ampIsOn(slot):
                //while a change is in progress the amp may still report the old one, we don't want to jump back and forth.
                guard state.loading == nil || state.loading == slot.map(Tone.preset) else { return .none }
                //we hear this one all the time, only a different one means that somebody pressed a button on the amp.
                if slot != state.current { state.playing = nil }
                state.current = slot
                return .none

            case let .tapped(tone):
                guard tone != state.selected else { return .none }
                return load(tone, &state)

            case .reloadTapped:
                //loading the same one again is how we throw away the changes.
                return state.selected.map { load($0, &state) } ?? .none

            case .nextTapped:
                return step(by: 1, &state)

            case .previousTapped:
                return step(by: -1, &state)

            case let .favoriteTapped(.preset(slot)):
                let memory = state.memory(of: slot)
                state.$favorites.withLock { favorites in
                    if favorites.remove(memory) == nil { favorites.insert(memory) }
                }
                return .none

            case let .favoriteTapped(.mine(id)):
                state.$library.withLock { $0.toggleFavorite(id) }
                return .none

            case let .saved(name, sound):
                let id = uuid()
                state.$library.withLock { $0.add(SavedSound(id: id, name: name, sound: sound)) }
                state.playing = id
                return .none

            case let .updated(sound):
                guard let id = state.playing else { return .none }
                state.$library.withLock { $0.update(id, with: sound) }
                return .none

            case let .renamed(id, name):
                state.$library.withLock { $0.rename(id, to: name) }
                return .none

            case let .deleted(id):
                state.$library.withLock { $0.remove(id) }
                guard state.playing == id else { return .none }
                state.playing = nil
                return .send(.playingSoundDeleted)

            case let .loadFinished(tone):
                switch tone {
                case let .preset(slot):
                    state.current = slot
                    state.playing = nil
                case let .mine(id):
                    state.playing = id
                }
                state.loading = nil
                return .none

            case let .loadFailed(problem):
                //one of ours may be there by halves, so we can't say it's playing.
                state.playing = nil
                state.loading = nil
                state.problem = problem
                return readCurrent()

            case .playingSoundDeleted:
                return .none
            }
        }
    }

    private func load(_ tone: Tone, _ state: inout State) -> Effect<Action> {

        guard !state.isLookOnly else { return .none }

        let work: @Sendable () async throws -> Void
        switch tone {
        case let .preset(slot):
            work = { [ampClient] in try await ampClient.loadPreset(slot) }
        case let .mine(id):
            guard let saved = state.library[id], saved.mode == state.mode else { return .none }
            work = { [ampClient] in try await ampClient.play(saved.sound) }
        }

        state.loading = tone
        state.problem = nil

        return .run { send in
            try await work()
            await send(.loadFinished(tone))
        } catch: { error, send in
            await send(.loadFailed(error.localizedDescription))
        }
        //if somebody is flipping through presets, only the last one matters.
        .cancellable(id: CancelID.load, cancelInFlight: true)
    }

    /// Moves through what's on the list, so with the favorites filter on this jumps between favorites.
    private func step(by offset: Int, _ state: inout State) -> Effect<Action> {

        let tones = state.visibleSounds.map { Tone.mine($0.id) } + state.visiblePresets.map { Tone.preset($0.slot) }
        guard !tones.isEmpty else { return .none }

        let ret: Tone
        if let selected = state.selected, let index = tones.firstIndex(of: selected) {
            ret = tones[(index + offset + tones.count) % tones.count]
        } else {
            ret = offset > 0 ? tones[0] : tones[tones.count - 1]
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

extension SharedKey where Self == FileStorageKey<SoundLibrary> {

    static var soundLibrary: Self {
        .fileStorage(.applicationSupportDirectory.appending(components: "KatanaAGoGo", "sound-library.json"))
    }
}

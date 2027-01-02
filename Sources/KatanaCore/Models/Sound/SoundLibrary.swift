import Foundation

/// A sound with a name that lives in the app. The amp has its 30 presets and doesn't know about these.
public struct SavedSound: Codable, Equatable, Identifiable, Sendable {

    public let id: UUID
    public var name: String
    public var sound: Sound
    public var isFavorite: Bool

    public init(id: UUID, name: String, sound: Sound, isFavorite: Bool = false) {
        self.id = id
        self.name = name
        self.sound = sound
        self.isFavorite = isFavorite
    }

    /// A guitar sound means nothing to the amp in bass mode, so each mode only sees its own.
    public var mode: InstrumentMode { sound.mode }
}

/// All the sounds of the person, as many as they want.
public struct SoundLibrary: Codable, Equatable, Sendable {

    public private(set) var sounds: [SavedSound] = []
    /// Before the library, a favorite was a preset with a sound on top. We bring those only once, if not they would come
    /// back after deleting them.
    public private(set) var hasOldFavorites = false

    public init() {}

    public subscript(id: SavedSound.ID) -> SavedSound? { sounds.first { $0.id == id } }

    public func sounds(for mode: InstrumentMode) -> [SavedSound] {
        sounds.filter { $0.mode == mode }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The same name, or with a number when there's another one called like that. Two equal names are hard to tell apart.
    public func freeName(_ wanted: String, for mode: InstrumentMode, except id: SavedSound.ID? = nil) -> String {

        let trimmed = wanted.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "My sound" : trimmed
        let taken = Set(sounds.filter { $0.mode == mode && $0.id != id }.map { $0.name.lowercased() })

        var ret = name
        var number = 2
        while taken.contains(ret.lowercased()) {
            ret = "\(name) \(number)"
            number += 1
        }
        return ret
    }

    public mutating func add(_ saved: SavedSound) {
        var saved = saved
        saved.name = freeName(saved.name, for: saved.mode)
        sounds.append(saved)
    }

    public mutating func update(_ id: SavedSound.ID, with sound: Sound) {
        change(id) { $0.sound = sound }
    }

    public mutating func rename(_ id: SavedSound.ID, to name: String) {
        guard let saved = self[id] else { return }
        let name = freeName(name, for: saved.mode, except: id)
        change(id) { $0.name = name }
    }

    public mutating func toggleFavorite(_ id: SavedSound.ID) {
        change(id) { $0.isFavorite.toggle() }
    }

    public mutating func remove(_ id: SavedSound.ID) {
        sounds.removeAll { $0.id == id }
    }

    /// The ones without a star come too. We used to keep their sound in case taking the star out was a mistake.
    public mutating func bringOldFavorites(_ old: [Int: Sound], starred: Set<Int>, id: () -> UUID) {
        guard !hasOldFavorites else { return }
        hasOldFavorites = true
        for (memory, sound) in old.sorted(by: { $0.key < $1.key }) {
            add(SavedSound(id: id(), name: sound.name, sound: sound, isFavorite: starred.contains(memory)))
        }
    }

    private mutating func change(_ id: SavedSound.ID, _ body: (inout SavedSound) -> Void) {
        guard let index = sounds.firstIndex(where: { $0.id == id }) else { return }
        body(&sounds[index])
    }
}

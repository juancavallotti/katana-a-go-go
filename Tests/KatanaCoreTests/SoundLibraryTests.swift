import Foundation
import Testing
@testable import KatanaCore

struct SoundLibraryTests {

    private func sound(_ mode: InstrumentMode, gain: Int = 0) -> Sound {
        var ret = Sound()
        ret[AmpPanel.type] = mode == .bass ? 6 : 1
        ret[AmpPanel.gain] = gain
        return ret
    }

    private func library(_ names: String..., mode: InstrumentMode = .guitar) -> SoundLibrary {
        var ret = SoundLibrary()
        for name in names { ret.add(SavedSound(id: UUID(), name: name, sound: sound(mode))) }
        return ret
    }

    @Test func eachModeHasItsOwn() {
        var library = library("Lead", "clean")
        library.add(SavedSound(id: UUID(), name: "Lead", sound: sound(.bass)))
        #expect(library.sounds(for: .guitar).map(\.name) == ["clean", "Lead"])
        #expect(library.sounds(for: .bass).map(\.name) == ["Lead"])
    }

    @Test func twoSoundsNeverHaveTheSameName() {
        var library = library("Lead", "lead", "  ")
        #expect(library.sounds.map(\.name) == ["Lead", "lead 2", "My sound"])

        //its own name doesn't count, so only changing the capitals works.
        library.rename(library.sounds[0].id, to: "LEAD")
        library.rename(library.sounds[2].id, to: "lead 2")
        #expect(library.sounds.map(\.name) == ["LEAD", "lead 2", "lead 2 2"])
    }

    @Test func survivesTheFile() throws {
        var library = library("Lead")
        library.update(library.sounds[0].id, with: sound(.guitar, gain: 40))
        library.toggleFavorite(library.sounds[0].id)
        let copy = try JSONDecoder().decode(SoundLibrary.self, from: JSONEncoder().encode(library))
        #expect(copy == library)
        #expect(copy.sounds[0].sound[AmpPanel.gain] == 40)
    }

    /// Nobody should lose a tone because we changed how we keep them, and a deleted one shouldn't come back.
    @Test func bringsTheOldFavoritesOnlyOnce() {

        let old = [3: sound(.guitar, gain: 10), 40: sound(.bass, gain: 20)]
        var library = library("Lead")
        library.bringOldFavorites(old, starred: [3]) { UUID() }

        #expect(library.sounds.count == 3)
        #expect(library.sounds(for: .bass).first?.sound[AmpPanel.gain] == 20)
        #expect(library.sounds.map(\.isFavorite) == [false, true, false])

        library.remove(library.sounds[1].id)
        library.bringOldFavorites(old, starred: [3]) { UUID() }
        #expect(library.sounds.count == 2)
    }
}

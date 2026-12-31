import Foundation

extension KatanaClient {

    /// Which preset is loaded, or nil when it's something we don't handle, like the bass memories.
    public func currentSlot() async throws -> PresetSlot? {
        let bytes = try await read(AmpMemoryMap.currentMemory, length: 1)
        return PresetSlot(index: Int(bytes[0]))
    }

    /// Reads the name straight from the saved memory, there is no need to load the preset first.
    public func name(of slot: PresetSlot, in mode: InstrumentMode = .guitar) async throws -> String {
        try await readName(at: AmpMemoryMap.savedSound(slot, in: mode))
    }

    public func activeSoundName() async throws -> String {
        try await readName(at: AmpMemoryMap.activeSound)
    }

    /// Asks the amp to switch and returns once the amp says it did.
    ///
    /// The switch itself is sent right away, what takes a while is the confirmation because the amp goes quiet
    /// after a change. It's fine to cancel this and load another one.
    public func load(_ slot: PresetSlot) async throws {

        dropQueuedChanges()
        try write([UInt8(slot.index)], to: AmpMemoryMap.currentMemory)

        let clock = ContinuousClock()
        let deadline = clock.now + timing.loadTimeout

        repeat {
            try await Task.sleep(for: timing.settleAfterLoad)

            do {
                if try await currentSlot() == slot { return }
            } catch KatanaError.noAnswer {
                //still busy, we'll ask again.
            }
        } while clock.now < deadline

        throw KatanaError.presetDidNotLoad(slot)
    }

    private func readName(at address: AmpAddress) async throws -> String {

        let bytes = try await read(address, length: AmpMemoryMap.nameHeaderLength + AmpMemoryMap.nameLength)
        let characters = bytes.dropFirst(AmpMemoryMap.nameHeaderLength).filter { (0x20..<0x7F).contains($0) }

        return String(decoding: characters, as: UTF8.self).trimmingCharacters(in: .whitespaces)
    }
}

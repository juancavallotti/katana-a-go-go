extension KatanaClient {

    /// Reads the sound that's playing, with the changes that haven't been saved.
    public func activeSound() async throws -> Sound {
        try await readSound(at: AmpMemoryMap.activeSound)
    }

    /// Reads a saved preset without loading it.
    public func savedSound(_ slot: PresetSlot, in mode: InstrumentMode = .guitar) async throws -> Sound {
        try await readSound(at: AmpMemoryMap.savedSound(slot, in: mode))
    }

    private func readSound(at start: AmpAddress) async throws -> Sound {

        var ret = Sound()
        for block in SoundBlock.allCases {
            //all the sounds have the same layout, so we fill it as if it was the active one.
            ret.apply(try await read(block.address(in: start), length: block.length), at: block.address())
        }
        return ret
    }

    /// Changes what we are hearing. It's gone when another preset is loaded, the saved ones are not touched.
    public func set(_ parameter: SoundParameter, to value: Int) {
        queueChange(parameter.encode(value), to: parameter.address)
    }
}

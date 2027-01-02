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

    /// Asks for everything again, the answers come through `messages`.
    ///
    /// The amp doesn't tell us what another app changed, so this is the only way to know. An answer can be older than
    /// what we just moved, whoever is listening has to deal with that.
    public func lookAgain() async throws {
        _ = try await read(AmpMemoryMap.currentMemory, length: 1)
        try await sayHelloIfForgotten()

        for block in SoundBlock.allCases {
            _ = try await read(block.address(), length: block.length)
        }
    }

    /// What the amp has for this one, after everything we had to send is there.
    public func value(of parameter: SoundParameter) async throws -> Int {
        if await finishSendingChanges() { try await Task.sleep(for: timing.settleAfterLoad) }
        return parameter.decode(try await read(parameter.address, length: parameter.width)[...])
    }

    /// Makes the amp sound like this, starting from whatever is playing. The saved presets are not touched.
    ///
    /// Only the differences are sent. It's fine to cancel this and load something else.
    public func play(_ sound: Sound) async throws {

        dropQueuedChanges()
        for change in sound.changes(from: try await activeSound()) {
            try Task.checkCancellation()
            try write(change.bytes, to: change.address)
            try await Task.sleep(for: timing.betweenChanges)
        }

        //the amp never confirms a change, so the only way to know is to look.
        guard sound.soundsLike(try await activeSound()) else { throw KatanaError.soundDidNotStick }
    }

    /// Changes what we are hearing. It's gone when another preset is loaded, the saved ones are not touched.
    public func set(_ parameter: SoundParameter, to value: Int) {
        queueChange(parameter.encode(value), to: parameter.address)
    }
}

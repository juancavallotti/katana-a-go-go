extension KatanaClient {

    /// Reads the sound that's playing, with the changes that haven't been saved.
    public func activeSound() async throws -> Sound {

        var ret = Sound()
        for block in SoundBlock.allCases {
            ret.apply(try await read(block.address(), length: block.length), at: block.address())
        }
        return ret
    }

    /// Changes what we are hearing. It's gone when another preset is loaded, the saved ones are not touched.
    public func set(_ parameter: SoundParameter, to value: Int) {
        queueChange(parameter.encode(value), to: parameter.address)
    }
}

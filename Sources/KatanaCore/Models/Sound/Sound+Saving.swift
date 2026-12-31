/// Keeping a sound for later, and what it takes to get back to it.
extension Sound: Codable {

    //the blocks go by name, so the files we already have survive if the list of blocks changes.
    public init(from decoder: any Decoder) throws {
        let saved = try [String: [UInt8]](from: decoder)
        self.init(blocks: SoundBlock.allCases.reduce(into: [:]) { ret, block in
            //anything the amp could not have sent is left out, we don't want to send it there.
            guard let bytes = saved["\(block)"], bytes.count == block.length, bytes.allSatisfy({ $0 < 0x80 }) else { return }
            ret[block] = bytes
        })
    }

    public func encode(to encoder: any Encoder) throws {
        try Dictionary(uniqueKeysWithValues: blocks.map { ("\($0.key)", $0.value) }).encode(to: encoder)
    }

    /// What has to be written on the amp to go from another sound to this one. The name stays out, that's not
    /// something you can hear.
    public func changes(from other: Sound) -> [(address: AmpAddress, bytes: [UInt8])] {

        SoundBlock.allCases.filter { $0 != .name }.flatMap { block -> [(address: AmpAddress, bytes: [UInt8])] in

            //if we didn't save this block we have nothing to say about it.
            guard let wanted = blocks[block] else { return [] }
            let current = other.bytes(of: block)

            //the big values take 4 bytes, so the 3 neighbors on each side go too and none of them arrives in half.
            var ranges: [ClosedRange<Int>] = []
            for index in wanted.indices where wanted[index] != current[index] {
                let start = max(index - 3, 0)
                let end = min(index + 3, wanted.count - 1)
                if let last = ranges.last, start <= last.upperBound + 1 {
                    ranges[ranges.count - 1] = last.lowerBound...end
                } else {
                    ranges.append(start...end)
                }
            }
            return ranges.map { (block.address().advanced(by: $0.lowerBound), Array(wanted[$0])) }
        }
    }

    public func soundsLike(_ other: Sound) -> Bool {
        changes(from: other).isEmpty
    }
}

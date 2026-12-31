import Foundation

/// Everything we know about a sound, as the raw bytes the amp uses.
///
/// We keep the bytes instead of nice properties because there are parts we don't understand yet, and this way
/// they are not lost. `SoundParameter` is the way to get something meaningful out of here.
public struct Sound: Equatable, Sendable {

    private(set) var blocks: [SoundBlock: [UInt8]]

    /// Starts with everything at zero.
    public init() {
        blocks = Dictionary(uniqueKeysWithValues: SoundBlock.allCases.map { ($0, Array(repeating: 0, count: $0.length)) })
    }

    init(blocks: [SoundBlock: [UInt8]]) {
        self.blocks = blocks
    }

    public subscript(parameter: SoundParameter) -> Int {
        get {
            parameter.decode(bytes(of: parameter.block)[parameter.offset..<(parameter.offset + parameter.width)])
        }
        set {
            replace(parameter.encode(newValue), in: parameter.block, at: parameter.offset)
        }
    }

    /// The amp doesn't tell us the mode, but the type of amp gives it away.
    public var mode: InstrumentMode { InstrumentMode(ampType: self[AmpPanel.type]) }

    public var name: String {
        let characters = bytes(of: .name).dropFirst(AmpMemoryMap.nameHeaderLength).filter { (0x20..<0x7F).contains($0) }
        return String(decoding: characters, as: UTF8.self).trimmingCharacters(in: .whitespaces)
    }

    public func bytes(of block: SoundBlock) -> [UInt8] {
        blocks[block] ?? Array(repeating: 0, count: block.length)
    }

    /// Takes a change that happened on the amp. Anything outside of the playing sound is ignored.
    public mutating func apply(_ bytes: [UInt8], at address: AmpAddress) {

        for block in SoundBlock.allCases {
            let start = address.linear - block.address().linear
            guard start < block.length, start + bytes.count > 0 else { continue }

            let skipped = max(-start, 0)
            replace(Array(bytes.dropFirst(skipped)), in: block, at: start + skipped)
        }
    }

    private mutating func replace(_ bytes: [UInt8], in block: SoundBlock, at offset: Int) {
        for (index, byte) in bytes.enumerated() where offset + index < block.length {
            blocks[block]?[offset + index] = byte
        }
    }
}

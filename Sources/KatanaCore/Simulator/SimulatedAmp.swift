import Foundation

/// An amp that lives in memory, so we can build and test without the real one plugged in.
///
/// It behaves the way we believe the Katana:GO does. When the real one proves us wrong, this is the
/// first place to fix.
public final class SimulatedAmp: AmpTransport, @unchecked Sendable {

    /// The bad habits of the real amp.
    public struct Quirks: Sendable {

        /// How many reads to ignore after a preset change.
        public var readsIgnoredAfterLoad: Int
        /// Replies longer than this are split.
        public var longestReply: Int

        public init(readsIgnoredAfterLoad: Int = 0, longestReply: Int = 128) {
            self.readsIgnoredAfterLoad = readsIgnoredAfterLoad
            self.longestReply = longestReply
        }
    }

    public let name = "Simulated Katana"
    public let incoming: AsyncStream<[UInt8]>

    private let continuation: AsyncStream<[UInt8]>.Continuation
    private let quirks: Quirks

    //everything below is protected by the lock, that's why we can promise this is sendable.
    private let lock = NSLock()
    private var memory: [Int: UInt8] = [:]
    private var readsToIgnore = 0
    private var received: [RolandMessage] = []

    public init(presetNames: [String] = SimulatedAmp.samplePresetNames, quirks: Quirks = Quirks()) {

        self.quirks = quirks
        (incoming, continuation) = AsyncStream.makeStream()

        for (slot, name) in zip(PresetSlot.all, presetNames) {
            let padded = name.padding(toLength: AmpMemoryMap.nameLength, withPad: " ", startingAt: 0)
            let nameAddress = AmpMemoryMap.savedSound(slot).advanced(by: AmpMemoryMap.nameHeaderLength)
            store(Array(padded.utf8), at: nameAddress)
            storeSampleSettings(for: slot)

            //the bass side only has names for now.
            let bassName = "Bass \(slot.label)".padding(toLength: AmpMemoryMap.nameLength, withPad: " ", startingAt: 0)
            let bassAddress = AmpMemoryMap.savedSound(slot, in: .bass).advanced(by: AmpMemoryMap.nameHeaderLength)
            store(Array(bassName.utf8), at: bassAddress)
        }
        copyToActiveSound(PresetSlot.all[0])
    }

    /// What the amp was told so far, for the tests to look at.
    public var receivedMessages: [RolandMessage] {
        lock.withLock { received }
    }

    public func send(_ bytes: [UInt8]) throws {

        guard let message = RolandMessage(bytes: bytes) else { return }

        let replies = lock.withLock { handle(message) }
        replies.forEach { continuation.yield($0.bytes) }
    }

    /// As if somebody changed the preset with the buttons on the amp.
    public func pressPresetButton(_ slot: PresetSlot) {
        lock.withLock { load(slot) }
        let message = RolandMessage.data(address: AmpMemoryMap.currentMemory, bytes: [UInt8(slot.index)])
        continuation.yield(message.bytes)
    }

    /// Same as pulling the cable.
    public func close() {
        continuation.finish()
    }

    private func handle(_ message: RolandMessage) -> [RolandMessage] {

        received.append(message)

        switch message {
        case let .data(address, bytes):
            store(bytes, at: address)
            if address == AmpMemoryMap.currentMemory, let slot = PresetSlot(index: Int(bytes.first ?? 0)) {
                load(slot)
                readsToIgnore = quirks.readsIgnoredAfterLoad
            }
            return []

        case let .request(address, length):
            guard readsToIgnore == 0 else {
                readsToIgnore -= 1
                return []
            }
            return stride(from: 0, to: length, by: quirks.longestReply).map { offset in
                let start = address.advanced(by: offset)
                let size = min(quirks.longestReply, length - offset)
                return .data(address: start, bytes: fetch(start, size))
            }
        }
    }

    private func load(_ slot: PresetSlot) {
        store([UInt8(slot.index)], at: AmpMemoryMap.currentMemory)
        copyToActiveSound(slot)
    }

    private func copyToActiveSound(_ slot: PresetSlot) {
        for block in SoundBlock.allCases {
            store(fetch(block.address(in: AmpMemoryMap.savedSound(slot)), block.length), at: block.address())
        }
    }

    /// Settings that look different on each preset, so it's easy to see on screen that something changed.
    private func storeSampleSettings(for slot: PresetSlot) {

        var sound = Sound()
        let index = slot.index

        for (offset, knob) in AmpPanel.knobs.enumerated() {
            sound[knob] = 30 + (index * 17 + offset * 23) % 60
        }
        sound[AmpPanel.type] = index % 5
        sound[AmpPanel.variation] = index % 2

        for (offset, pedal) in Pedal.allCases.enumerated() {
            sound[pedal.switchParameter] = (index + offset) % 3 == 0 ? 1 : 0
            sound[pedal.typeParameter] = (index + offset * 2) % 5
            for (position, knob) in pedal.knobs(in: sound).enumerated() {
                let share = 25 + (index * 13 + position * 31) % 60
                sound[knob] = knob.range.lowerBound + (knob.range.upperBound - knob.range.lowerBound) * share / 100
            }
        }

        for block in SoundBlock.allCases where block != .name {
            store(sound.bytes(of: block), at: block.address(in: AmpMemoryMap.savedSound(slot)))
        }
    }

    private func store(_ bytes: [UInt8], at address: AmpAddress) {
        for (offset, byte) in bytes.enumerated() {
            memory[address.linear + offset] = byte
        }
    }

    private func fetch(_ address: AmpAddress, _ length: Int) -> [UInt8] {
        (0..<length).map { memory[address.linear + $0] ?? 0 }
    }
}

extension SimulatedAmp {

    //these are made up, we'll know the real factory names once we read them from an amp.
    public static let samplePresetNames = [
        "Sunday Clean", "Glass Chorus", "Warm Jazz",
        "Edge of Breakup", "Tweed Crunch", "Texas Shuffle",
        "Classic Rock", "Plexi Stack", "Brown Lead",
        "Tight Rhythm", "Drop D Chug", "Modern High Gain",
        "Singing Solo", "Delay Lead", "Wah Funk",
        "Slapback Twang", "Surf Tremolo", "Country Comp",
        "Shoegaze Wall", "Ambient Swell", "Dotted Eighths",
        "Fuzz Box", "Octave Fuzz", "Phaser Groove",
        "Acoustic Sim", "Fingerstyle Hall", "Rotary Blues",
        "Doom Sludge", "Punk Downstroke", "Bedroom Quiet",
    ]
}

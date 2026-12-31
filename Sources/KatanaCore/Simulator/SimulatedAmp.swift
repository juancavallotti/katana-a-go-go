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
    private var isIgnoringChanges = false

    private let mode: InstrumentMode

    public init(mode: InstrumentMode = .guitar, quirks: Quirks = Quirks()) {

        self.mode = mode
        self.quirks = quirks
        (incoming, continuation) = AsyncStream.makeStream()

        //just like the real one, both sets of memories are always there no matter the mode.
        for mode in InstrumentMode.allCases {
            for (slot, name) in zip(PresetSlot.all, Self.samplePresetNames(for: mode)) {
                let padded = name.padding(toLength: AmpMemoryMap.nameLength, withPad: " ", startingAt: 0)
                let address = AmpMemoryMap.savedSound(slot, in: mode).advanced(by: AmpMemoryMap.nameHeaderLength)
                store(Array(padded.utf8), at: address)
                storeSampleSettings(for: slot, in: mode)
            }
        }
        copyToActiveSound(PresetSlot.all[0])
    }

    /// What the amp was told so far, for the tests to look at.
    public var receivedMessages: [RolandMessage] {
        lock.withLock { received }
    }

    public func send(_ bytes: [UInt8]) throws {

        answers(to: bytes).forEach { continuation.yield($0.bytes) }
    }

    private func answers(to bytes: [UInt8]) -> [RolandMessage] {
        guard let message = RolandMessage(bytes: bytes) else { return [] }
        return lock.withLock { handle(message) }
    }

    /// Another way into the same amp, like Bluetooth while the cable is in. Each one only hears its own answers, the
    /// real amp doesn't tell one app what the other one changed.
    public func anotherConnection() -> any AmpTransport { OtherConnection(amp: self) }

    private final class OtherConnection: AmpTransport {

        let name = "Simulated Katana"
        let incoming: AsyncStream<[UInt8]>
        private let continuation: AsyncStream<[UInt8]>.Continuation
        private let amp: SimulatedAmp

        init(amp: SimulatedAmp) {
            self.amp = amp
            (incoming, continuation) = AsyncStream.makeStream()
        }

        func send(_ bytes: [UInt8]) throws { amp.answers(to: bytes).forEach { continuation.yield($0.bytes) } }

        func close() { continuation.finish() }
    }

    /// As if somebody used the buttons on the amp, without the amp saying a word about it.
    public func touch(_ parameter: SoundParameter, _ value: Int) {
        lock.withLock { store(parameter.encode(value), at: parameter.address) }
    }

    /// From here on it listens, answers, and doesn't change anything in the sound.
    public func ignoreChanges(_ isIgnoring: Bool = true) {
        lock.withLock { isIgnoringChanges = isIgnoring }
    }

    /// As if somebody changed the preset with the buttons on the amp.
    public func pressPresetButton(_ slot: PresetSlot) {
        lock.withLock { load(slot) }
        let message = RolandMessage.data(address: AmpMemoryMap.currentMemory, bytes: [UInt8(slot.index)])
        continuation.yield(message.bytes)
    }

    /// The real one does this by itself, for example when a phone leaves its Bluetooth.
    public func forgetTheEditor() {
        lock.withLock { store([0], at: AmpMemoryMap.editorMode) }
    }

    /// Same as pulling the cable.
    public func close() {
        continuation.finish()
    }

    private func handle(_ message: RolandMessage) -> [RolandMessage] {

        received.append(message)

        switch message {
        case let .data(address, bytes):
            if isIgnoringChanges, address >= AmpMemoryMap.activeSound, address < AmpMemoryMap.editorMode { return [] }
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
            store(fetch(block.address(in: AmpMemoryMap.savedSound(slot, in: mode)), block.length), at: block.address())
        }
    }

    /// Settings that look different on each preset, so it's easy to see on screen that something changed.
    private func storeSampleSettings(for slot: PresetSlot, in mode: InstrumentMode) {

        var sound = Sound()
        let index = slot.index

        for (offset, knob) in AmpPanel.knobs(for: mode).enumerated() {
            let share = 30 + (index * 17 + offset * 23) % 60
            sound[knob] = knob.range.upperBound * share / 100
        }
        let ampTypes = AmpPanel.types(for: mode)
        sound[AmpPanel.type] = ampTypes[index % ampTypes.count].value
        sound[AmpPanel.variation] = index % 2

        switch mode {
        case .guitar:
            sound[SignalChain.chain] = index % 7
            sound[SignalChain.cabinet] = index % 4
        case .bass:
            sound[SignalChain.chain] = 7 + index % 2
        }

        for (offset, pedal) in Pedal.board(for: mode).enumerated() {
            sound[pedal.switchParameter] = (index + offset) % 3 == 0 ? 1 : 0
            let types = pedal.types(for: mode)
            if let type = pedal.typeParameter { sound[type] = types[(index + offset * 2) % types.count].value }
            if let position = pedal.positionParameter { sound[position] = (index + offset) % 2 }
            //the knobs go last, their values are the ones people see on the board.
            for (position, knob) in (pedal.settings(in: sound).filter { $0 != pedal.positionParameter } + pedal.knobs(in: sound)).enumerated() {
                let share = 25 + (index * 13 + position * 31) % 60
                sound[knob] = knob.range.lowerBound + (knob.range.upperBound - knob.range.lowerBound) * share / 100
            }
        }

        for block in SoundBlock.allCases where block != .name {
            store(sound.bytes(of: block), at: block.address(in: AmpMemoryMap.savedSound(slot, in: mode)))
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

    public static func samplePresetNames(for mode: InstrumentMode) -> [String] {
        switch mode {
        case .guitar: samplePresetNames
        case .bass: PresetSlot.all.map { "Bass \($0.label)" }
        }
    }

    //these are made up, so nobody confuses the simulated amp with a real one.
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

import Foundation

/// Talks to the amp in terms of reads, writes and presets.
///
/// Initially, the user will want to call `connect()`, which starts listening and tells the amp there is an
/// editor around. Next, they will want to read names or load presets. Finally, `disconnect()` lets the amp
/// go back to its own business.
public actor KatanaClient {

    /// The amp is not in a hurry, these are the waits that make it reliable.
    public struct Timing: Sendable {

        public var replyTimeout: Duration
        public var readAttempts: Int
        public var settleAfterLoad: Duration
        public var loadTimeout: Duration
        public var betweenChanges: Duration

        public init(
            replyTimeout: Duration = .milliseconds(700),
            readAttempts: Int = 4,
            settleAfterLoad: Duration = .milliseconds(500),
            loadTimeout: Duration = .seconds(12),
            betweenChanges: Duration = .milliseconds(25)
        ) {
            self.replyTimeout = replyTimeout
            self.readAttempts = readAttempts
            self.settleAfterLoad = settleAfterLoad
            self.loadTimeout = loadTimeout
            self.betweenChanges = betweenChanges
        }
    }

    /// Everything the amp tells us, replies included. Turning a knob on the amp shows up here, which is what
    /// we need to follow along and also to figure out the addresses we don't know yet.
    /// Only one consumer is supported. It finishes when the amp goes away.
    public nonisolated let messages: AsyncStream<RolandMessage>

    public nonisolated var ampName: String { transport.name }

    private struct PendingRead {
        let id: Int
        let address: AmpAddress
        var bytes: [UInt8?]
        let continuation: CheckedContinuation<[UInt8]?, Never>
    }

    private let transport: any AmpTransport
    let timing: Timing
    private let messagesContinuation: AsyncStream<RolandMessage>.Continuation

    private var assembler = SysExAssembler()
    private var listening: Task<Void, Never>?
    private var isClosed = false
    private var isTuning = false
    private(set) var isLookOnly: Bool
    private var pending: PendingRead?
    private var lastReadId = 0
    private var lastRead: Task<Void, Never>?
    private var queuedChanges: [(address: AmpAddress, bytes: [UInt8])] = []
    private var sendingChanges: Task<Void, Never>?

    /// With `lookOnly` on we never write to the amp, not even to say hello, until somebody calls `unlock()`.
    public init(transport: any AmpTransport, timing: Timing = Timing(), lookOnly: Bool = false) {
        self.isLookOnly = lookOnly
        self.transport = transport
        self.timing = timing
        //if nobody is listening we don't want this growing forever.
        (messages, messagesContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(256))
    }

    public func connect() throws {

        guard listening == nil else { return }

        listening = Task { [weak self, incoming = transport.incoming] in
            for await chunk in incoming {
                await self?.receive(chunk)
            }
            await self?.finish()
        }

        if !isLookOnly { try sayHello() }
    }

    /// From here on we can change things on the amp.
    public func unlock() throws {
        guard isLookOnly else { return }
        isLookOnly = false
        try sayHello()
    }

    /// The amp can forget about us with the cable still in, we saw it happen when a phone left its Bluetooth. After
    /// that it ignores part of what we ask for, until we say hello again.
    func sayHelloIfForgotten() async throws {
        guard !isLookOnly, try await read(AmpMemoryMap.editorMode, length: 1) == [0] else { return }
        try sayHello()
    }

    private func sayHello() throws {
        try write([1], to: AmpMemoryMap.editorMode)
    }

    /// The same thing the BOSS app does when somebody opens its tuner.
    public func setTunerMode(_ isOn: Bool) throws {
        //without a hello it doesn't listen, and saying it twice doesn't hurt.
        if isOn { try sayHello() }
        try write([isOn ? 1 : 0], to: AmpMemoryMap.tunerMode)
        isTuning = isOn
    }

    public func disconnect() {

        guard !isClosed else { return }

        //we don't want to leave with the amp stuck in the tuner.
        if isTuning { try? setTunerMode(false) }

        //if the cable is already out this fails, and that's fine because we are leaving anyway.
        //and in look only mode there was no hello, so there is no goodbye either.
        try? write([0], to: AmpMemoryMap.editorMode)
        transport.close()
        finish()
    }

    // MARK: - Reads and writes

    public func read(_ address: AmpAddress, length: Int) async throws -> [UInt8] {

        //the amp handles one read at a time, so each one waits in line for the one before.
        let previous = lastRead
        let read = Task {
            await previous?.value
            return try await self.readWithRetries(address, length: length)
        }
        lastRead = Task { _ = await read.result }

        //whoever stopped caring takes its place out of the line too.
        return try await withTaskCancellationHandler {
            try await read.value
        } onCancel: {
            read.cancel()
        }
    }

    /// Writes don't wait in line behind the reads, so switching presets is always immediate.
    public func write(_ bytes: [UInt8], to address: AmpAddress) throws {

        guard !isClosed else { throw KatanaError.disconnected }
        guard !isLookOnly else { throw KatanaError.lookOnly }

        //until we have a backup feature, there is no way to write on top of the saved presets.
        let lastAddress = address.advanced(by: max(bytes.count - 1, 0))
        let saved = AmpMemoryMap.savedMemories
        guard lastAddress < saved.lowerBound || address >= saved.upperBound else {
            throw KatanaError.savedMemoryIsReadOnly(address)
        }

        try transport.send(RolandMessage.data(address: address, bytes: bytes).bytes)
    }

    /// A knob in motion produces way more values than what the amp can take. So here we send them at the pace the
    /// amp likes, and when a knob moves again before its turn, only the latest position goes out.
    public func queueChange(_ bytes: [UInt8], to address: AmpAddress) {

        if let index = queuedChanges.firstIndex(where: { $0.address == address }) {
            queuedChanges[index].bytes = bytes
        } else {
            queuedChanges.append((address, bytes))
        }

        guard sendingChanges == nil else { return }

        sendingChanges = Task {
            while !queuedChanges.isEmpty {
                let change = queuedChanges.removeFirst()
                //if this fails it's because the amp is gone, and `messages` already tells that story.
                try? write(change.bytes, to: change.address)
                try? await Task.sleep(for: timing.betweenChanges)
            }
            sendingChanges = nil
        }
    }

    /// Gives back false when there was nothing to wait for.
    func finishSendingChanges() async -> Bool {
        guard let sendingChanges else { return false }
        await sendingChanges.value
        return true
    }

    /// Whatever was on its way belongs to the sound we are leaving, it would ruin the next one.
    func dropQueuedChanges() {
        queuedChanges.removeAll()
    }

    private func readWithRetries(_ address: AmpAddress, length: Int) async throws -> [UInt8] {

        for _ in 0..<timing.readAttempts {

            try Task.checkCancellation()
            guard !isClosed else { throw KatanaError.disconnected }

            if let ret = try await readOnce(address, length: length) {
                return ret
            }
        }

        throw isClosed ? KatanaError.disconnected : KatanaError.noAnswer(address)
    }

    private func readOnce(_ address: AmpAddress, length: Int) async throws -> [UInt8]? {

        lastReadId += 1
        let id = lastReadId

        try transport.send(RolandMessage.request(address: address, length: length).bytes)

        let timeout = Task { [timing] in
            try await Task.sleep(for: timing.replyTimeout)
            self.giveUp(on: id)
        }
        defer { timeout.cancel() }

        //the reply can't sneak in before this, we are holding the actor until the continuation is stored.
        return await withCheckedContinuation { continuation in
            pending = PendingRead(
                id: id,
                address: address,
                bytes: Array(repeating: nil, count: length),
                continuation: continuation
            )
        }
    }

    private func giveUp(on id: Int) {
        guard let read = pending, read.id == id else { return }
        pending = nil
        read.continuation.resume(returning: nil)
    }

    // MARK: - What comes from the amp

    private func receive(_ chunk: [UInt8]) {

        for bytes in assembler.append(chunk) {

            guard let message = RolandMessage(bytes: bytes) else { continue }

            if case let .data(address, data) = message {
                fillPendingRead(address, data)
            }
            messagesContinuation.yield(message)
        }
    }

    private func fillPendingRead(_ address: AmpAddress, _ data: [UInt8]) {

        guard var read = pending else { return }

        //long replies come in pieces, so we place each byte by its address and wait until there are no holes.
        let start = address.linear - read.address.linear
        for (offset, byte) in data.enumerated() where read.bytes.indices.contains(start + offset) {
            read.bytes[start + offset] = byte
        }

        let received = read.bytes.compactMap { $0 }
        guard received.count == read.bytes.count else {
            pending = read
            return
        }

        pending = nil
        read.continuation.resume(returning: received)
    }

    private func finish() {

        isClosed = true
        listening?.cancel()
        if let read = pending { giveUp(on: read.id) }
        messagesContinuation.finish()
    }
}

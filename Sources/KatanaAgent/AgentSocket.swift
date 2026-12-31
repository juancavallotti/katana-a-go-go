import Darwin
import Foundation

/// The door between the app and the little program that the agents start.
///
/// It's a file and not a network port, so no web page and no other computer can knock, and only the same person can open it.
/// One line goes in with the request and another one comes back.
public enum AgentSocket {

    public enum Failure: LocalizedError, Equatable {

        case appIsClosed
        case noAnswer
        case couldNotOpen

        public var errorDescription: String? {
            switch self {
            case .appIsClosed: "Katana a Go Go is not open. Ask the person to open it and connect the amp, and try again."
            case .noAnswer: "The app didn't answer. Ask the person if it's still open."
            case .couldNotOpen: "I couldn't start listening to AI agents."
            }
        }
    }

    /// Next to the favorites. The variable is to try things without bothering the app that's open.
    public static var defaultPath: String {
        ProcessInfo.processInfo.environment["KATANA_AGENT_SOCKET"]
            ?? URL.applicationSupportDirectory.appending(components: "KatanaAGoGo", "agent.sock").path(percentEncoded: false)
    }

    //way more than a whole sound in words.
    private static let longestLine = 1_000_000

    // MARK: The side of the agent

    public static func ask(_ request: AgentRequest, at path: String = defaultPath) throws -> AgentReply {

        guard let door = connect(to: path) else { throw Failure.appIsClosed }
        defer { close(door) }

        //the app answers right away, unless something is really wrong.
        var patience = timeval(tv_sec: 10, tv_usec: 0)
        setsockopt(door, SOL_SOCKET, SO_RCVTIMEO, &patience, socklen_t(MemoryLayout<timeval>.size))

        guard let question = try? JSONEncoder().encode(request), send(question, to: door),
              let line = readLine(from: door), let ret = try? JSONDecoder().decode(AgentReply.self, from: line)
        else { throw Failure.noAnswer }
        return ret
    }

    // MARK: The side of the app

    /// Listens until the listener goes away. When there are two copies of the app open, the first one keeps the agents.
    public static func listen(
        at path: String = defaultPath, answer: @escaping @Sendable (AgentRequest) async -> AgentReply
    ) throws -> Listener {

        if let other = connect(to: path) {
            close(other)
            throw Failure.couldNotOpen
        }

        let folder = URL(filePath: path).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        //what's left from an app that didn't close well.
        unlink(path)

        let door = socket(AF_UNIX, SOCK_STREAM, 0)
        guard door >= 0 else { throw Failure.couldNotOpen }
        //nobody gets in until we call listen, so there's time to close it for the rest of the people.
        guard withAddress(of: path, { bind(door, $0, $1) }) == 0, chmod(path, 0o600) == 0, Darwin.listen(door, 8) == 0 else {
            close(door)
            throw Failure.couldNotOpen
        }
        return Listener(door: door, path: path, answer: answer)
    }

    public final class Listener: @unchecked Sendable {

        private let source: any DispatchSourceRead

        fileprivate init(door: Int32, path: String, answer: @escaping @Sendable (AgentRequest) async -> AgentReply) {

            source = DispatchSource.makeReadSource(fileDescriptor: door, queue: DispatchQueue(label: "agents"))
            source.setEventHandler {
                let guest = accept(door, nil, nil)
                guard guest >= 0 else { return }
                //each one waits in its own thread, a slow one doesn't stop the rest.
                Thread.detachNewThread { AgentSocket.attend(guest, answer) }
            }
            source.setCancelHandler {
                close(door)
                unlink(path)
            }
            source.resume()
        }

        deinit { source.cancel() }

        public func stop() { source.cancel() }
    }

    private static func attend(_ guest: Int32, _ answer: @escaping @Sendable (AgentRequest) async -> AgentReply) {

        prepare(guest)
        var patience = timeval(tv_sec: 10, tv_usec: 0)
        setsockopt(guest, SOL_SOCKET, SO_RCVTIMEO, &patience, socklen_t(MemoryLayout<timeval>.size))

        guard let line = readLine(from: guest) else {
            close(guest)
            return
        }
        guard let request = try? JSONDecoder().decode(AgentRequest.self, from: line) else {
            reply(.problem("I didn't understand that, maybe the app and the agent tool are from different versions."), to: guest)
            return
        }
        Task { reply(await answer(request), to: guest) }
    }

    private static func reply(_ reply: AgentReply, to guest: Int32) {
        if let data = try? JSONEncoder().encode(reply) { _ = send(data, to: guest) }
        close(guest)
    }

    // MARK: The plumbing

    private static func connect(to path: String) -> Int32? {
        let ret = socket(AF_UNIX, SOCK_STREAM, 0)
        guard ret >= 0 else { return nil }
        prepare(ret)
        guard withAddress(of: path, { Darwin.connect(ret, $0, $1) }) == 0 else {
            close(ret)
            return nil
        }
        return ret
    }

    /// Without this, writing to somebody who left closes the whole app.
    private static func prepare(_ socket: Int32) {
        var yes: Int32 = 1
        setsockopt(socket, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
    }

    private static func withAddress(of path: String, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        //the system leaves around a hundred characters for the path.
        guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else { return -1 }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }

        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    private static func send(_ data: Data, to socket: Int32) -> Bool {
        var rest = data + [UInt8(ascii: "\n")]
        while !rest.isEmpty {
            let sent = rest.withUnsafeBytes { write(socket, $0.baseAddress, $0.count) }
            guard sent > 0 else { return false }
            rest = Data(rest.dropFirst(sent))
        }
        return true
    }

    private static func readLine(from socket: Int32) -> Data? {
        var ret = Data()
        var piece = [UInt8](repeating: 0, count: 65_536)
        while ret.count < longestLine {
            let count = read(socket, &piece, piece.count)
            guard count > 0 else { return nil }
            if let end = piece[..<count].firstIndex(of: UInt8(ascii: "\n")) { return ret + piece[..<end] }
            ret += piece[..<count]
        }
        return nil
    }
}

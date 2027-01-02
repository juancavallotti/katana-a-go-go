import Darwin
import Foundation

/// Waits behind an open door until somebody comes. It closes when this goes away.
public final class AgentListener: @unchecked Sendable {

    private let source: any DispatchSourceRead

    init(door: Int32, whenClosed: @escaping @Sendable () -> Void = {}, attend: @escaping @Sendable (Int32) -> Void) {

        source = DispatchSource.makeReadSource(fileDescriptor: door, queue: DispatchQueue(label: "agents"))
        source.setEventHandler {
            let guest = accept(door, nil, nil)
            guard guest >= 0 else { return }
            //each one waits in its own thread, a slow one doesn't stop the rest.
            Thread.detachNewThread { attend(guest) }
        }
        source.setCancelHandler {
            close(door)
            whenClosed()
        }
        source.resume()
    }

    deinit { source.cancel() }

    public func stop() { source.cancel() }
}

/// What both doors need to move bytes.
enum Plumbing {

    static func prepare(_ socket: Int32, patience seconds: Int) {
        //without this, writing to somebody who left closes the whole app.
        var yes: Int32 = 1
        setsockopt(socket, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
        var patience = timeval(tv_sec: seconds, tv_usec: 0)
        setsockopt(socket, SOL_SOCKET, SO_RCVTIMEO, &patience, socklen_t(MemoryLayout<timeval>.size))
    }

    static func send(_ data: Data, to socket: Int32) -> Bool {
        var rest = data
        while !rest.isEmpty {
            let sent = rest.withUnsafeBytes { write(socket, $0.baseAddress, $0.count) }
            guard sent > 0 else { return false }
            rest = Data(rest.dropFirst(sent))
        }
        return true
    }

    /// Nil when there's nothing else to read.
    static func read(from socket: Int32) -> Data? {
        var piece = [UInt8](repeating: 0, count: 65_536)
        let count = Darwin.read(socket, &piece, piece.count)
        return count > 0 ? Data(piece[..<count]) : nil
    }
}

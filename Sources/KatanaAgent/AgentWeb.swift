import Darwin
import Foundation

/// The same server with a URL (Streamable HTTP, in the words of MCP), for the agents that connect instead of starting a program.
///
/// Any web page that's open in a browser can knock on a port of this computer, so there are three locks: we only listen on
/// 127.0.0.1, we don't talk to browsers, and the URL has a key that nobody can guess. It's http because the messages
/// never leave the computer, and a certificate for localhost would bring more trouble than it takes away.
public enum AgentWeb {

    public enum Failure: LocalizedError {
        case couldNotOpen

        public var errorDescription: String? { "I couldn't open the URL for AI agents, maybe another program is using it." }
    }

    /// Always the same one, the agents write it down. The variable is to try things without bothering the app that's open.
    public static var defaultPort: UInt16 {
        ProcessInfo.processInfo.environment["KATANA_AGENT_PORT"].flatMap(UInt16.init) ?? 25282
    }

    //way more than what any of the tools needs.
    private static let longestHead = 65_536
    private static let longestBody = 1_000_000

    public static func listen(
        on port: UInt16 = defaultPort, key: String, ask: @escaping @Sendable (AgentRequest) throws -> AgentReply
    ) throws -> AgentListener {

        let door = socket(AF_INET, SOCK_STREAM, 0)
        guard door >= 0 else { throw Failure.couldNotOpen }

        //without this we would have to wait a while after closing the app to open it again.
        var yes: Int32 = 1
        setsockopt(door, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))

        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
        let isOpen = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(door, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        } == 0 && Darwin.listen(door, 8) == 0

        guard isOpen else {
            close(door)
            throw Failure.couldNotOpen
        }

        let desk = AgentWebDesk(server: MCPServer(ask: ask), port: port, key: key)
        return AgentListener(door: door) { guest in
            Plumbing.prepare(guest, patience: 10)
            if let request = read(from: guest) {
                _ = Plumbing.send(desk.answer(request).data, to: guest)
            }
            close(guest)
        }
    }

    /// Nil when it's not worth an answer, like somebody that left in the middle.
    private static func read(from guest: Int32) -> WebRequest? {

        let end = Data("\r\n\r\n".utf8)
        var received = Data()
        var headEnd: Range<Data.Index>?
        while headEnd == nil {
            guard received.count < longestHead, let more = Plumbing.read(from: guest) else { return nil }
            received += more
            headEnd = received.range(of: end)
        }
        guard let headEnd, var ret = WebRequest(head: String(decoding: received[..<headEnd.lowerBound], as: UTF8.self)) else { return nil }

        guard let length = Int(ret.headers["content-length"] ?? "0"), (0...longestBody).contains(length) else { return nil }
        var body = Data(received[headEnd.upperBound...])
        while body.count < length {
            guard let more = Plumbing.read(from: guest) else { return nil }
            body += more
        }
        ret.body = String(decoding: body.prefix(length), as: UTF8.self)
        return ret
    }
}

/// What makes the URL private. It lives next to the library, and only the person can read it.
public enum AgentKey {

    /// The same one every time, if it changed the agents would have to be connected again.
    public static func load(
        from file: URL = .applicationSupportDirectory.appending(components: "KatanaAGoGo", "agent-key")
    ) throws -> String {

        if let saved = try? String(contentsOf: file, encoding: .utf8), saved.count == 32 { return saved }

        var random = SystemRandomNumberGenerator()
        let ret = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &random)) }.joined()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        //it's born closed, so there's no moment when somebody else can read it.
        try? FileManager.default.removeItem(at: file)
        guard FileManager.default.createFile(atPath: file.path(percentEncoded: false), contents: Data(ret.utf8), attributes: [.posixPermissions: 0o600])
        else { throw AgentWeb.Failure.couldNotOpen }
        return ret
    }
}

struct WebRequest {

    var method: String
    var path: String
    /// The names are in lowercase, everybody writes them in a different way.
    var headers: [String: String] = [:]
    var body = ""
}

extension WebRequest {

    init?(head: String) {
        let lines = head.components(separatedBy: "\r\n")
        let first = lines[0].split(separator: " ")
        guard first.count == 3, first[2].hasPrefix("HTTP/1") else { return nil }
        self.init(method: String(first[0]), path: String(first[1]))

        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { return nil }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
    }
}

struct WebResponse: Equatable {

    let status: Int
    var body = ""

    private static let names = [
        200: "OK", 202: "Accepted", 400: "Bad Request", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed",
    ]

    /// One answer for each connection, it's a lot simpler and here nobody notices the difference.
    var data: Data {
        var head = "HTTP/1.1 \(status) \(Self.names[status] ?? "")\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n"
        if !body.isEmpty { head += "Content-Type: application/json\r\n" }
        if status == 405 { head += "Allow: POST\r\n" }
        return Data((head + "\r\n" + body).utf8)
    }
}

/// Decides who gets in, and passes the messages to the same server that the other agents use.
struct AgentWebDesk {

    let server: MCPServer
    let port: UInt16
    let key: String

    func answer(_ request: WebRequest) -> WebResponse {

        //a page can make its own domain point here, but then the name it came looking for gives it away.
        let host = request.headers["host"]
        guard host == "127.0.0.1:\(port)" || host == "localhost:\(port)" else { return WebResponse(status: 403) }
        //browsers always say which page is asking, and no page has anything to do here.
        guard request.headers["origin"] == nil else { return WebResponse(status: 403) }
        guard request.path == "/mcp/\(key)" else { return WebResponse(status: 404) }
        //the older agents try a GET to hear news from us, and this is how we say that there are none.
        guard request.method == "POST" else { return WebResponse(status: 405) }

        guard let message = try? JSONDecoder().decode(JSON.self, from: Data(request.body.utf8)) else {
            return WebResponse(status: 400, body: server.answer(request.body) ?? "")
        }
        guard case .object = message else {
            return WebResponse(status: 400, body: server.failure(-32600, "One message at a time", id: .null))
        }
        if let problem = headerProblem(request.headers, message) { return WebResponse(status: 400, body: problem) }

        guard let body = server.answer(request.body) else { return WebResponse(status: 202) }
        return WebResponse(status: status(of: body, isModern: asked(message) != nil), body: body)
    }

    private func asked(_ message: JSON) -> JSON? { message["params"]?["_meta"]?["io.modelcontextprotocol/protocolVersion"] }

    /// Since 2026 some of what's in the message is repeated in the headers, and we can't trust it if they don't match.
    private func headerProblem(_ headers: [String: String], _ message: JSON) -> String? {

        let id = message["id"] ?? .null
        let version = headers["mcp-protocol-version"]

        guard let asked = asked(message) else {
            //before that there was only the version, and the first ones didn't even have it.
            guard let version, !MCPServer.olderVersions.contains(version) else { return nil }
            return version == MCPServer.version
                ? server.failure(-32020, "The version is in the headers but not in the message", id: id)
                : server.unsupported(.string(version), id: id)
        }

        func mismatch(_ name: String) -> String { server.failure(-32020, "Header mismatch: \(name)", id: id) }

        guard let version, asked == .string(version) else { return mismatch("MCP-Protocol-Version") }
        //we don't know the rules of the other versions, the server says which ones we speak.
        guard version == MCPServer.version, message["id"] != nil else { return nil }
        guard let method = message["method"]?.string, headers["mcp-method"] == method else { return mismatch("Mcp-Method") }
        if method == "tools/call" {
            guard let name = headers["mcp-name"], decode(name) == message["params"]?["name"]?.string else { return mismatch("Mcp-Name") }
        }
        return nil
    }

    /// What doesn't fit in a header comes as =?base64?...?=
    private func decode(_ value: String) -> String? {
        guard value.hasPrefix("=?base64?"), value.hasSuffix("?="), value.count >= 11 else { return value }
        return Data(base64Encoded: String(value.dropFirst(9).dropLast(2))).map { String(decoding: $0, as: UTF8.self) }
    }

    private func status(of body: String, isModern: Bool) -> Int {
        guard let reply = try? JSONDecoder().decode(JSON.self, from: Data(body.utf8)), let code = reply["error"]?["code"] else { return 200 }
        switch code {
        case -32700, -32600, -32020, -32022: return 400
        //for the older agents a 404 means something else, that they have to start over.
        case -32601: return isModern ? 404 : 200
        default: return 200
        }
    }
}

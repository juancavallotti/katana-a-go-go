import Foundation
import KatanaCore
import Testing
@testable import KatanaAgent

struct SoundInWordsTests {

    private func sound(_ mode: InstrumentMode) -> Sound {
        var ret = Sound()
        ret[AmpPanel.type] = mode == .bass ? 6 : 1
        return ret
    }

    /// An agent only has the names, so two things with the same one would be a trap. We go through every type there is.
    @Test(arguments: InstrumentMode.allCases) func theNamesAreNeverRepeated(mode: InstrumentMode) {

        for pedal in Pedal.board(for: mode) {
            for type in pedal.types(for: mode).map(\.value) + (pedal.typeParameter == nil ? [0] : []) {
                var sound = sound(mode)
                if let parameter = pedal.typeParameter { sound[parameter] = type }

                let sections = SoundSection.all(in: sound)
                #expect(Set(sections.map(\.name)).count == sections.count)
                for section in sections {
                    let names = section.settings.map(\.name)
                    #expect(Set(names).count == names.count, "\(section.name) with type \(type): \(names)")
                }
            }
        }
    }

    /// The type goes first and the rest is about the new one.
    @Test func changesTheTypeAndThenWhatIsInside() throws {

        let changes = try sound(.bass).resolve([
            AgentChange(section: "comp", setting: "type", value: "Limiter"),
            AgentChange(section: "Comp", setting: "Threshold", value: 40),
            AgentChange(section: "Comp", setting: "On", value: true),
        ])
        #expect(changes.map(\.text) == ["Comp, Type: Limiter", "Comp, Threshold: 40", "Comp, On: On"])
        #expect(changes.map(\.value) == [1, 40, 1])
    }

    @Test func understandsWhatAPersonWouldRead() throws {
        let changes = try sound(.bass).resolve([
            AgentChange(section: "Amp", setting: "Low Freq", value: "500 Hz"),
            AgentChange(section: "EQ", setting: "Low", value: "+3"),
        ])
        #expect(changes.map(\.value) == [14, 23])
    }

    @Test(arguments: [
        AgentChange(section: "Toaster", setting: "On", value: true),
        AgentChange(section: "Amp", setting: "Presence", value: 10), //only guitars have it
        AgentChange(section: "Amp", setting: "Gain", value: 101),
        AgentChange(section: "Amp", setting: "Gain", value: "a lot"),
        AgentChange(section: "Amp", setting: "Type", value: "Lead"), //that would be asking for a guitar amp
        AgentChange(section: "Amp", setting: "Type", value: 3),
    ])
    func saysNoToWhatItDoesNotUnderstand(change: AgentChange) {
        #expect(throws: Sound.Misunderstood.self) { try sound(.bass).resolve([change]) }
    }

    @Test func describesTheSound() {
        let words = sound(.bass).description(preset: "A-1 FLAT")
        #expect(words["instrument"] == "bass")
        let amp = words["sections"]?.array?.first
        #expect(amp?["name"] == "Amp")
        #expect(amp?["settings"]?.array?.first?["value"] == "Flat")
    }
}

struct MCPServerTests {

    private let server = MCPServer { request in
        switch request {
        case .hello: AgentReply("hi")
        case .look: AgentReply("a sound")
        case let .change(summary, changes): AgentReply("\(summary) \(changes.count)")
        case .undo: throw AgentSocket.Failure.appIsClosed
        case let .list(search, source): AgentReply("\(source) \(search)")
        case let .load(id, losingChanges): AgentReply("\(id) \(losingChanges)")
        case let .save(name): AgentReply(name)
        }
    }

    private func answer(_ line: String) throws -> JSON {
        try JSONDecoder().decode(JSON.self, from: Data(#require(server.answer(line)).utf8))
    }

    private let meta = #""_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}"#

    @Test func shakesHandsWithTheOlderAgents() throws {
        let reply = try answer(#"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{}}}"#)
        #expect(reply["id"] == 0)
        #expect(reply["result"]?["protocolVersion"] == "2025-06-18")
        #expect(server.answer(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
    }

    @Test func introducesItselfToTheNewOnes() throws {
        let reply = try answer(#"{"jsonrpc":"2.0","id":"a","method":"server/discover","params":{\#(meta)}}"#)
        #expect(reply["id"] == "a")
        #expect(reply["result"]?["resultType"] == "complete")
        #expect(reply["result"]?["supportedVersions"]?.array?.first == "2026-07-28")
    }

    @Test func saysWhichVersionsItKnows() throws {
        let reply = try answer(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"1900-01-01"}}}"#)
        #expect(reply["error"]?["code"] == -32022)
        #expect(reply["error"]?["data"]?["requested"] == "1900-01-01")
    }

    @Test func callsTheTools() throws {

        let tools = try answer(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{\#(meta)}}"#)
        #expect(tools["result"]?["tools"]?.array?.compactMap { $0["name"]?.string } == [
            "get_sound", "change_sound", "undo_changes", "list_sounds", "load_sound", "save_sound",
        ])

        let change = try answer(#"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"change_sound","arguments":{"summary":"Warm","changes":[{"section":"Amp","setting":"Gain","value":10}]}}}"#)
        #expect(change["result"]?["content"]?.array?.first?["text"] == "Warm 1")
        #expect(change["result"]?["isError"] == false)
    }

    private func call(_ tool: String, _ arguments: String) throws -> JSON {
        try answer(#"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"\#(tool)","arguments":\#(arguments)}}"#)
    }

    @Test func callsTheOnesOfTheLibrary() throws {

        func text(_ reply: JSON) -> String? { reply["result"]?["content"]?.array?.first?["text"]?.string }

        #expect(try text(call("list_sounds", "{}")) == "all ")
        #expect(try text(call("list_sounds", #"{"search":"lead","source":"my_sounds"}"#)) == "mySounds lead")
        #expect(try text(call("load_sound", #"{"id":"A-5"}"#)) == "A-5 false")
        #expect(try text(call("load_sound", #"{"id":"A-5","discard_changes":true}"#)) == "A-5 true")
        #expect(try text(call("save_sound", #"{"name":"Warm"}"#)) == "Warm")
        #expect(try call("save_sound", #"{"name":" "}"#)["error"]?["code"] == -32602)
        #expect(try call("list_sounds", #"{"source":"fridge"}"#)["error"]?["code"] == -32602)
    }

    /// The agent has to be able to read what's wrong, a protocol error doesn't always get to it.
    @Test func tellsWhenTheAppIsClosed() throws {
        let reply = try answer(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"undo_changes"}}"#)
        #expect(reply["result"]?["isError"] == true)
        #expect(reply["result"]?["content"]?.array?.first?["text"]?.string?.contains("not open") == true)
    }

    @Test func survivesAnything() throws {
        #expect(try answer("hello")["error"]?["code"] == -32700)
        #expect(try answer(#"{"jsonrpc":"2.0","id":1,"method":"make/coffee"}"#)["error"]?["code"] == -32601)
        #expect(try answer(#"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"change_sound","arguments":{"summary":"x","changes":[{}]}}}"#)["error"]?["code"] == -32602)
    }
}

struct AgentSocketTests {

    //short on purpose, the system doesn't take long ones.
    private let path = "/tmp/katana-\(UUID().uuidString.prefix(8)).sock"

    @Test func goesThereAndBack() async throws {

        let listener = try AgentSocket.listen(at: path) { request in
            request == .look ? AgentReply(String(repeating: "sound ", count: 50_000)) : .problem("no")
        }
        defer { listener.stop() }

        #expect(try AgentSocket.ask(.look, at: path).text.count == 300_000)
        let change = AgentRequest.change(summary: "ñ\n", [AgentChange(section: "Amp", setting: "Gain", value: 3)])
        #expect(try AgentSocket.ask(change, at: path) == .problem("no"))

        let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        //the first app keeps it.
        #expect(throws: AgentSocket.Failure.couldNotOpen) { try AgentSocket.listen(at: path) { _ in AgentReply("") } }
    }

    @Test func knowsWhenNobodyIsHome() {
        #expect(throws: AgentSocket.Failure.appIsClosed) { try AgentSocket.ask(.look, at: path) }
    }
}

struct AgentWebTests {

    private let desk = AgentWebDesk(server: MCPServer { _ in AgentReply("a sound") }, port: 1234, key: "abc")
    private let look = #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"get_sound"}}"#
    private let modernLook = #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"get_sound","_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}}}"#

    private func status(
        _ body: String, method: String = "POST", path: String = "/mcp/abc", host: String = "127.0.0.1:1234", _ headers: [String: String] = [:]
    ) -> Int {
        desk.answer(WebRequest(method: method, path: path, headers: headers.merging(["host": host]) { $1 }, body: body)).status
    }

    /// This is the one that matters: a page on the internet must never get to the amp.
    @Test func webPagesStayOut() {
        #expect(status(look) == 200)
        #expect(status(look, ["origin": "https://example.com"]) == 403)
        #expect(status(look, ["origin": "null"]) == 403)
        #expect(status(look, ["origin": "http://localhost:1234"]) == 403)
        #expect(status(look, host: "example.com:1234") == 403)
        #expect(status(look, host: "127.0.0.1") == 403)
        #expect(status(look, path: "/mcp") == 404)
        #expect(status(look, path: "/mcp/abd") == 404)
        #expect(status("", method: "OPTIONS") == 405)
        #expect(status("", method: "GET") == 405)
    }

    @Test func theOlderAgentsComeWithoutTheNewHeaders() {
        #expect(status(look, ["mcp-protocol-version": "2025-11-25"]) == 200)
        #expect(status(look, ["mcp-protocol-version": "1900-01-01"]) == 400)
        #expect(status(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == 202)
        #expect(status(#"{"jsonrpc":"2.0","id":1,"method":"make/coffee"}"#) == 200)
        #expect(status("hello") == 400)
        #expect(status("[\(look)]") == 400)
    }

    @Test func theHeadersHaveToMatchTheMessage() {
        let headers = ["mcp-protocol-version": "2026-07-28", "mcp-method": "tools/call", "mcp-name": "get_sound"]
        #expect(status(modernLook, headers) == 200)
        #expect(status(modernLook, headers.merging(["mcp-name": "=?base64?Z2V0X3NvdW5k?="]) { $1 }) == 200)
        #expect(status(modernLook, headers.merging(["mcp-name": "undo_changes"]) { $1 }) == 400)
        #expect(status(modernLook, headers.merging(["mcp-method": "ping"]) { $1 }) == 400)
        #expect(status(modernLook) == 400)
        #expect(status(look, headers) == 400)
    }

    /// The real thing, with the plumbing.
    @Test func goesThereAndBack() async throws {

        let port = UInt16.random(in: 20_000...30_000)
        let listener = try AgentWeb.listen(on: port, key: "abc") { _ in AgentReply(String(repeating: "sound ", count: 50_000)) }
        defer { listener.stop() }

        var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(port)/mcp/abc")))
        request.httpMethod = "POST"
        request.httpBody = Data(look.utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        #expect(data.count > 300_000)
    }

    @Test func theKeyStaysTheSame() throws {
        let file = URL.temporaryDirectory.appending(components: UUID().uuidString, "agent-key")
        let key = try AgentKey.load(from: file)
        #expect(key.count == 32)
        #expect(try AgentKey.load(from: file) == key)
        #expect(try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.posixPermissions] as? Int == 0o600)
    }
}

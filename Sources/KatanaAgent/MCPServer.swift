import Foundation

/// Speaks MCP, the protocol AI agents use to find and call tools.
///
/// It gets one line and gives back one line, or nil when there's nothing to say. The protocol changed a lot in 2026:
/// before, everything started with an `initialize`, and now each request brings its own version. We don't know which
/// agent people will bring, so we speak both.
public struct MCPServer: Sendable {

    static let version = "2026-07-28"
    static let olderVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    private static let me: JSON = ["name": "katana-a-go-go", "title": "Katana a Go Go", "version": "1.0"]

    private let ask: @Sendable (AgentRequest) throws -> AgentReply

    /// `ask` is how it gets to the app.
    public init(ask: @escaping @Sendable (AgentRequest) throws -> AgentReply) {
        self.ask = ask
    }

    public func answer(_ line: String) -> String? {

        guard let message = try? JSONDecoder().decode(JSON.self, from: Data(line.utf8)) else {
            return failure(-32700, "That's not JSON", id: .null)
        }
        //without an id it's only a notification, nobody waits for an answer.
        guard let id = message["id"] else { return nil }
        guard let method = message["method"]?.string else { return failure(-32600, "There's no method", id: id) }

        let meta = message["params"]?["_meta"]
        let asked = meta?["io.modelcontextprotocol/protocolVersion"]
        if let asked {
            guard asked == .string(Self.version) else {
                return unsupported(asked, id: id)
            }
            guard meta?["io.modelcontextprotocol/clientCapabilities"] != nil else {
                return failure(-32602, "Missing io.modelcontextprotocol/clientCapabilities", id: id)
            }
        }

        do {
            var ret = try result(of: method, params: message["params"] ?? [:])
            if asked != nil {
                ret["resultType"] = "complete"
                ret["_meta"] = ["io.modelcontextprotocol/serverInfo": Self.me]
            }
            return (["jsonrpc": "2.0", "id": id, "result": .object(ret)] as JSON).text
        } catch let problem as Problem {
            return failure(problem.code, problem.text, id: id)
        } catch {
            return failure(-32603, error.localizedDescription, id: id)
        }
    }

    private struct Problem: Error {
        let code: Int
        let text: String
    }

    private func result(of method: String, params: JSON) throws -> [String: JSON] {
        switch method {
        case "initialize":
            sayHello()
            //we agree to the version they ask for if we know it, and if not they decide what to do with ours.
            let asked = params["protocolVersion"]?.string ?? ""
            return [
                "protocolVersion": .string(Self.olderVersions.contains(asked) ? asked : Self.olderVersions[0]),
                "capabilities": ["tools": [:]], "serverInfo": Self.me, "instructions": .string(Self.instructions),
            ]
        case "server/discover":
            sayHello()
            return [
                "supportedVersions": .array(([Self.version] + Self.olderVersions).map { .string($0) }),
                "capabilities": ["tools": [:]], "instructions": .string(Self.instructions),
                "ttlMs": 3_600_000, "cacheScope": "public",
            ]
        case "ping":
            return [:]
        case "tools/list":
            return ["tools": Self.tools, "ttlMs": 3_600_000, "cacheScope": "public"]
        case "tools/call":
            return try call(params)
        default:
            throw Problem(code: -32601, text: "I don't know \(method)")
        }
    }

    /// If the app is closed there's nobody to greet, and the agent finds out when it asks for something.
    private func sayHello() { _ = try? ask(.hello) }

    private func call(_ params: JSON) throws -> [String: JSON] {

        let request = try request(for: params["name"]?.string ?? "", with: params["arguments"] ?? [:])
        let reply: AgentReply
        do {
            reply = try ask(request)
        } catch {
            //the agent can read this one and tell the person what to do.
            reply = .problem(error.localizedDescription)
        }
        return ["content": [["type": "text", "text": .string(reply.text)]], "isError": .bool(reply.isProblem)]
    }

    private func request(for tool: String, with arguments: JSON) throws -> AgentRequest {
        switch tool {
        case "get_sound":
            return .look
        case "undo_changes":
            return .undo
        case "list_sounds":
            let source = arguments["source"]?.string ?? AgentSource.all.rawValue
            guard let source = AgentSource(rawValue: source) else {
                throw Problem(code: -32602, text: "There's no source called \(source)")
            }
            return .list(search: arguments["search"]?.string ?? "", source)
        case "load_sound":
            guard let id = arguments["id"]?.string else { throw Problem(code: -32602, text: "load_sound needs an id") }
            return .load(id: id, losingChanges: arguments["discard_changes"] == true)
        case "save_sound":
            guard let name = arguments["name"]?.string, name.contains(where: { !$0.isWhitespace }) else {
                throw Problem(code: -32602, text: "save_sound needs a name")
            }
            return .save(name: name)
        case "change_sound":
            guard let summary = arguments["summary"]?.string, let changes = arguments["changes"]?.array, !changes.isEmpty else {
                throw Problem(code: -32602, text: "change_sound needs a summary and at least one change")
            }
            return .change(summary: summary, try changes.map {
                guard let section = $0["section"]?.string, let setting = $0["setting"]?.string, let value = $0["value"] else {
                    throw Problem(code: -32602, text: "Each change needs a section, a setting and a value")
                }
                return AgentChange(section: section, setting: setting, value: value)
            })
        default:
            throw Problem(code: -32602, text: "There's no tool called \(tool)")
        }
    }

    func unsupported(_ version: JSON, id: JSON) -> String {
        failure(-32022, "Unsupported protocol version", id: id, data: [
            "supported": .array(([Self.version] + Self.olderVersions).map { .string($0) }), "requested": version,
        ])
    }

    func failure(_ code: Int, _ text: String, id: JSON, data: JSON? = nil) -> String {
        var error: [String: JSON] = ["code": .number(Double(code)), "message": .string(text)]
        error["data"] = data
        return (["jsonrpc": "2.0", "id": id, "error": .object(error)] as JSON).text
    }

    static let instructions = """
        Helps a guitar or bass player shape the tone of their Boss Katana:GO amp, through the Katana a Go Go app they have \
        open. The person hears every change right away and sees the knobs move, but you can't hear anything, so ask them \
        how it sounds. Start with get_sound. Make a few changes at a time and explain in plain words what each one does \
        and why. Be careful with big jumps in level or gain, they may be wearing headphones. Your changes are only \
        on the sound that's playing, and undo_changes takes them all back. The amp has 30 presets for guitar and 30 for \
        bass, in the banks A, B and C with slots 1 to 10, and they are read only for you. The app also has My Sounds, the library of the person: \
        when they like a result, offer to keep it there with save_sound. list_sounds and load_sound go through both. \
        Changing between guitar and bass mode is done on the amp itself, and the app explains how if they click the \
        metal guitar or bass.
        """

    //always in the same order, some agents keep them.
    static let tools: JSON = [
        [
            "name": "get_sound",
            "title": "See the sound",
            "description": """
                The sound that's playing on the amp now: every section (the amp, the routing and each pedal), with its \
                settings, their current values and what they accept. A pedal only does something when its On setting is On.
                """,
            "inputSchema": ["type": "object", "properties": [:], "additionalProperties": false],
            "annotations": ["readOnlyHint": true, "openWorldHint": false],
        ],
        [
            "name": "change_sound",
            "title": "Change the sound",
            "description": """
                Changes settings of the sound that's playing. Use the names of sections and settings that get_sound gives. \
                The changes go in order, and the type of a pedal decides which settings it has, so change the type first. \
                If one is wrong nothing changes, and the answer says why. Saved presets are never touched.
                """,
            "inputSchema": [
                "type": "object",
                "properties": [
                    "summary": [
                        "type": "string",
                        "description": "What you are going for in a few words, the person sees it in the app. Like \"Warmer, with less bite\"",
                    ],
                    "changes": [
                        "type": "array",
                        "minItems": 1,
                        "items": [
                            "type": "object",
                            "properties": [
                                "section": ["type": "string", "description": "Like \"Amp\" or \"Reverb\""],
                                "setting": ["type": "string", "description": "Like \"Gain\", \"On\" or \"Type\""],
                                "value": [
                                    "type": ["number", "string"],
                                    "description": """
                                        A number between min and max, or a text exactly like the ones in options or \
                                        reads, such as "Hall" or "500 Hz"
                                        """,
                                ],
                            ],
                            "required": ["section", "setting", "value"],
                            "additionalProperties": false,
                        ],
                    ],
                ],
                "required": ["summary", "changes"],
                "additionalProperties": false,
            ],
            "annotations": ["readOnlyHint": false, "destructiveHint": false, "idempotentHint": true, "openWorldHint": false],
        ],
        [
            "name": "undo_changes",
            "title": "Undo everything",
            "description": """
                Puts back every setting you changed since this preset was loaded, all in one step. What the person changed \
                by hand somewhere else stays.
                """,
            "inputSchema": ["type": "object", "properties": [:], "additionalProperties": false],
            "annotations": ["readOnlyHint": false, "destructiveHint": false, "idempotentHint": true, "openWorldHint": false],
        ],
        [
            "name": "list_sounds",
            "title": "Find sounds",
            "description": """
                The sounds the person can play in the mode the amp is in: My Sounds, which live in the app, and the presets \
                of the amp by bank. It gives the id that load_sound needs, and which one is playing.
                """,
            "inputSchema": [
                "type": "object",
                "properties": [
                    "search": ["type": "string", "description": "Part of the name, or a place like \"A-5\" or \"Bank A\""],
                    "source": [
                        "type": "string", "enum": .array(AgentSource.allCases.map { .string($0.rawValue) }),
                        "description": "Where to look, everywhere if it's missing",
                    ],
                ],
                "additionalProperties": false,
            ],
            "annotations": ["readOnlyHint": true, "openWorldHint": false],
        ],
        [
            "name": "load_sound",
            "title": "Play a sound",
            "description": """
                Plays one of the sounds from list_sounds in place of the one that's playing. If there are changes that were \
                not saved it doesn't do it: ask the person if they want to keep them with save_sound, or lose them with \
                discard_changes.
                """,
            "inputSchema": [
                "type": "object",
                "properties": [
                    "id": ["type": "string", "description": "From list_sounds"],
                    "discard_changes": ["type": "boolean", "description": "Only if the person said that losing the changes is fine"],
                ],
                "required": ["id"],
                "additionalProperties": false,
            ],
            "annotations": ["readOnlyHint": false, "destructiveHint": true, "idempotentHint": true, "openWorldHint": false],
        ],
        [
            "name": "save_sound",
            "title": "Save the sound",
            "description": """
                Keeps the sound that's playing in My Sounds, as a new one. It never replaces another sound, and the presets \
                of the amp stay the same. Do it when the person wants to keep it.
                """,
            "inputSchema": [
                "type": "object",
                "properties": ["name": ["type": "string", "description": "Short, the person sees it on a list. Like \"Warm jazz\""]],
                "required": ["name"],
                "additionalProperties": false,
            ],
            "annotations": ["readOnlyHint": false, "destructiveHint": false, "idempotentHint": false, "openWorldHint": false],
        ],
    ]
}

import ComposableArchitecture
import Foundation
import KatanaAgent

/// Something an AI agent asked for, it's waiting until we answer.
struct AgentCall: Equatable, Sendable {

    let id = UUID()
    let request: AgentRequest
    let answer: @Sendable (AgentReply) -> Void

    static func == (one: AgentCall, other: AgentCall) -> Bool { one.id == other.id }
}

enum AgentNews: Equatable, Sendable {
    /// The agents can come in through this URL too.
    case opened(url: String)
    case asked(AgentCall)
}

/// How the AI agents of this computer get to the app.
@DependencyClient
struct AgentClient: Sendable {

    /// It keeps the doors open until the task is cancelled.
    var news: @Sendable () throws -> AsyncStream<AgentNews>
}

extension AgentClient: DependencyKey {

    static let liveValue = AgentClient(
        news: {
            #if os(macOS)
            let (ret, continuation) = AsyncStream<AgentNews>.makeStream()
            let listener = try AgentSocket.listen { request in
                await withCheckedContinuation { reply in
                    continuation.yield(.asked(AgentCall(request: request) { reply.resume(returning: $0) }))
                }
            }

            //who comes through the URL ends up at the same door as the rest, so the rules are the same for everybody.
            var web: AgentListener?
            if let key = try? AgentKey.load() {
                web = try? AgentWeb.listen(key: key) { try AgentSocket.ask($0) }
                if web != nil { continuation.yield(.opened(url: "http://127.0.0.1:\(AgentWeb.defaultPort)/mcp/\(key)")) }
            }
            continuation.onTermination = { [web] _ in
                web?.stop()
                listener.stop()
            }
            return ret
            #else
            //on a phone there are no other programs to talk to.
            return .finished
            #endif
        }
    )
}

extension DependencyValues {

    var agentClient: AgentClient {
        get { self[AgentClient.self] }
        set { self[AgentClient.self] = newValue }
    }
}

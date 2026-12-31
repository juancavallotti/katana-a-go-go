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

/// How the AI agents of this computer get to the app.
@DependencyClient
struct AgentClient: Sendable {

    /// It keeps the door open until the task is cancelled.
    var calls: @Sendable () throws -> AsyncStream<AgentCall>
}

extension AgentClient: DependencyKey {

    static let liveValue = AgentClient(
        calls: {
            #if os(macOS)
            let (ret, continuation) = AsyncStream<AgentCall>.makeStream()
            let listener = try AgentSocket.listen { request in
                await withCheckedContinuation { reply in
                    continuation.yield(AgentCall(request: request) { reply.resume(returning: $0) })
                }
            }
            continuation.onTermination = { _ in listener.stop() }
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

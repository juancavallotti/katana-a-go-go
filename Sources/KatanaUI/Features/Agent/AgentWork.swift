import KatanaCore

/// What the AI agent did to the sound we are hearing.
struct AgentWork: Equatable {

    /// In the words of the agent, the last thing it was going for.
    var summary: String
    /// How each thing was before the agent touched it for the first time.
    var before: [SoundParameter: Int] = [:]
}

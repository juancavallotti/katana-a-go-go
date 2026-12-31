/// What an AI agent can ask from the app. Saving is not here on purpose: an agent works on the sound that's playing, and
/// what to keep is up to the person.
public enum AgentRequest: Equatable, Codable, Sendable {

    case look
    /// The summary is for the person, it shows up in the app.
    case change(summary: String, [AgentChange])
    case undo
}

public struct AgentChange: Equatable, Codable, Sendable {

    /// "Amp", "Routing" or the name of a pedal.
    public let section: String
    public let setting: String
    /// A number is the value the amp uses, and a text is how a person reads it.
    public let value: JSON

    public init(section: String, setting: String, value: JSON) {
        self.section = section
        self.setting = setting
        self.value = value
    }
}

public struct AgentReply: Equatable, Codable, Sendable {

    public let text: String
    public let isProblem: Bool

    public init(_ text: String) {
        self.text = text
        isProblem = false
    }

    private init(problem: String) {
        text = problem
        isProblem = true
    }

    public static func problem(_ text: String) -> AgentReply { AgentReply(problem: text) }
}

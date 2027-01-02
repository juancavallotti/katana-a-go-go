/// What an AI agent can ask from the app. It can add sounds to the library, but replacing or deleting the ones of the person
/// is not here on purpose.
public enum AgentRequest: Equatable, Codable, Sendable {

    /// An agent just started and has nothing to ask yet. It's for the app to tell the person that the connection works.
    case hello
    case look
    /// The summary is for the person, it shows up in the app.
    case change(summary: String, [AgentChange])
    case undo
    case list(search: String, AgentSource)
    /// The id is one of those that `list` gives.
    case load(id: String, losingChanges: Bool)
    case save(name: String)
}

public enum AgentSource: String, CaseIterable, Codable, Sendable {
    case all
    case amp
    case mySounds = "my_sounds"
    case favorites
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

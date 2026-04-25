public enum RunItem: Sendable, Equatable {
    case messageOutput(MessageOutputItem)
    case toolCall(ToolCallItem)
    case toolCallOutput(ToolCallOutputItem)
}

public struct RunItemAgent: Sendable, Equatable {
    public let name: String

    public init(name: String) {
        self.name = name
    }
}

public struct MessageOutputItem: Sendable, Equatable {
    public let agent: RunItemAgent
    public let text: String
    public let responseID: String?

    public init(agent: RunItemAgent, text: String, responseID: String?) {
        self.agent = agent
        self.text = text
        self.responseID = responseID
    }
}

public struct ToolCallItem: Sendable, Equatable {
    public let agent: RunItemAgent
    public let callID: String
    public let name: String
    public let arguments: String
    public let responseID: String?

    public init(agent: RunItemAgent, callID: String, name: String, arguments: String, responseID: String?) {
        self.agent = agent
        self.callID = callID
        self.name = name
        self.arguments = arguments
        self.responseID = responseID
    }
}

public struct ToolCallOutputItem: Sendable, Equatable {
    public let agent: RunItemAgent
    public let callID: String
    public let output: String

    public init(agent: RunItemAgent, callID: String, output: String) {
        self.agent = agent
        self.callID = callID
        self.output = output
    }
}

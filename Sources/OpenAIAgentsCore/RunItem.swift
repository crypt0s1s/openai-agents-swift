public enum RunItem: Sendable, Equatable {
    case messageOutput(MessageOutputItem)
    case toolCall(ToolCallItem)
    case toolCallOutput(ToolCallOutputItem)
    case hostedToolCall(HostedToolCallItem)
    case handoffCall(HandoffCallItem)
    case handoffOutput(HandoffOutputItem)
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

public struct HostedToolCallItem: Sendable, Equatable {
    public let agent: RunItemAgent
    public let toolCall: HostedToolCall
    public let responseID: String?

    public init(agent: RunItemAgent, toolCall: HostedToolCall, responseID: String?) {
        self.agent = agent
        self.toolCall = toolCall
        self.responseID = responseID
    }
}

public struct HandoffCallItem: Sendable, Equatable {
    public let agent: RunItemAgent
    public let targetAgent: RunItemAgent
    public let callID: String
    public let name: String
    public let arguments: String
    public let responseID: String?

    public init(
        agent: RunItemAgent,
        targetAgent: RunItemAgent,
        callID: String,
        name: String,
        arguments: String,
        responseID: String?
    ) {
        self.agent = agent
        self.targetAgent = targetAgent
        self.callID = callID
        self.name = name
        self.arguments = arguments
        self.responseID = responseID
    }
}

public struct HandoffOutputItem: Sendable, Equatable {
    public let sourceAgent: RunItemAgent
    public let targetAgent: RunItemAgent
    public let callID: String
    public let output: String

    public init(sourceAgent: RunItemAgent, targetAgent: RunItemAgent, callID: String, output: String) {
        self.sourceAgent = sourceAgent
        self.targetAgent = targetAgent
        self.callID = callID
        self.output = output
    }
}

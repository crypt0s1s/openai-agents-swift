public struct GuardrailFunctionOutput: Sendable, Equatable {
    public let outputInfo: JSONValue?
    public let tripwireTriggered: Bool

    public init(outputInfo: JSONValue? = nil, tripwireTriggered: Bool) {
        self.outputInfo = outputInfo
        self.tripwireTriggered = tripwireTriggered
    }
}

public enum GuardrailKind: String, Sendable, Equatable {
    case input
    case output
}

public struct GuardrailMetadata: Sendable, Equatable {
    public let kind: GuardrailKind
    public let name: String

    public init(kind: GuardrailKind, name: String) {
        self.kind = kind
        self.name = name
    }
}

public struct InputGuardrailResult: Sendable, Equatable {
    public let guardrail: GuardrailMetadata
    public let output: GuardrailFunctionOutput

    public init(guardrail: GuardrailMetadata, output: GuardrailFunctionOutput) {
        self.guardrail = guardrail
        self.output = output
    }
}

public struct OutputGuardrailResult<Output: Sendable>: Sendable {
    public let guardrail: GuardrailMetadata
    public let agent: RunItemAgent
    public let agentOutput: Output
    public let output: GuardrailFunctionOutput

    public init(
        guardrail: GuardrailMetadata,
        agent: RunItemAgent,
        agentOutput: Output,
        output: GuardrailFunctionOutput
    ) {
        self.guardrail = guardrail
        self.agent = agent
        self.agentOutput = agentOutput
        self.output = output
    }
}

public struct InputGuardrail<Context: Sendable, Output: Sendable>: Sendable {
    public let name: String
    public let execute: @Sendable (
        RunContext<Context>,
        Agent<Context, Output>,
        String
    ) async throws -> GuardrailFunctionOutput

    public init(
        name: String,
        execute: @escaping @Sendable (
            RunContext<Context>,
            Agent<Context, Output>,
            String
        ) async throws -> GuardrailFunctionOutput
    ) {
        self.name = name
        self.execute = execute
    }
}

public struct OutputGuardrail<Context: Sendable, Output: Sendable>: Sendable {
    public let name: String
    public let execute: @Sendable (
        RunContext<Context>,
        Agent<Context, Output>,
        Output
    ) async throws -> GuardrailFunctionOutput

    public init(
        name: String,
        execute: @escaping @Sendable (
            RunContext<Context>,
            Agent<Context, Output>,
            Output
        ) async throws -> GuardrailFunctionOutput
    ) {
        self.name = name
        self.execute = execute
    }
}

public enum ToolGuardrailBehavior: Sendable, Equatable {
    case allow
    case rejectContent(String)
    case throwException
}

public struct ToolGuardrailFunctionOutput: Sendable, Equatable {
    public let outputInfo: JSONValue?
    public let behavior: ToolGuardrailBehavior

    public init(outputInfo: JSONValue? = nil, behavior: ToolGuardrailBehavior) {
        self.outputInfo = outputInfo
        self.behavior = behavior
    }

    public static func allow(outputInfo: JSONValue? = nil) -> Self {
        Self(outputInfo: outputInfo, behavior: .allow)
    }

    public static func rejectContent(_ message: String, outputInfo: JSONValue? = nil) -> Self {
        Self(outputInfo: outputInfo, behavior: .rejectContent(message))
    }

    public static func throwException(outputInfo: JSONValue? = nil) -> Self {
        Self(outputInfo: outputInfo, behavior: .throwException)
    }
}

public enum ToolGuardrailKind: String, Sendable, Equatable {
    case input
    case output
}

public struct ToolGuardrailMetadata: Sendable, Equatable {
    public let kind: ToolGuardrailKind
    public let name: String
    public let toolName: String
    public let callID: String
    public let agent: RunItemAgent

    public init(kind: ToolGuardrailKind, name: String, toolName: String, callID: String, agent: RunItemAgent) {
        self.kind = kind
        self.name = name
        self.toolName = toolName
        self.callID = callID
        self.agent = agent
    }
}

public struct ToolInputGuardrailResult: Sendable, Equatable {
    public let guardrail: ToolGuardrailMetadata
    public let output: ToolGuardrailFunctionOutput

    public init(guardrail: ToolGuardrailMetadata, output: ToolGuardrailFunctionOutput) {
        self.guardrail = guardrail
        self.output = output
    }
}

public struct ToolOutputGuardrailResult: Sendable, Equatable {
    public let guardrail: ToolGuardrailMetadata
    public let output: ToolGuardrailFunctionOutput

    public init(guardrail: ToolGuardrailMetadata, output: ToolGuardrailFunctionOutput) {
        self.guardrail = guardrail
        self.output = output
    }
}

public struct ToolInputGuardrailData<Context: Sendable>: Sendable {
    public let context: RunContext<Context>
    public let agent: RunItemAgent
    public let toolCall: ToolCallItem

    public init(context: RunContext<Context>, agent: RunItemAgent, toolCall: ToolCallItem) {
        self.context = context
        self.agent = agent
        self.toolCall = toolCall
    }
}

public struct ToolOutputGuardrailData<Context: Sendable>: Sendable {
    public let context: RunContext<Context>
    public let agent: RunItemAgent
    public let toolCall: ToolCallItem
    public let output: String

    public init(context: RunContext<Context>, agent: RunItemAgent, toolCall: ToolCallItem, output: String) {
        self.context = context
        self.agent = agent
        self.toolCall = toolCall
        self.output = output
    }
}

public struct ToolInputGuardrail<Context: Sendable>: Sendable {
    public let name: String
    public let execute: @Sendable (ToolInputGuardrailData<Context>) async throws -> ToolGuardrailFunctionOutput

    public init(
        name: String,
        execute: @escaping @Sendable (ToolInputGuardrailData<Context>) async throws -> ToolGuardrailFunctionOutput
    ) {
        self.name = name
        self.execute = execute
    }
}

public struct ToolOutputGuardrail<Context: Sendable>: Sendable {
    public let name: String
    public let execute: @Sendable (ToolOutputGuardrailData<Context>) async throws -> ToolGuardrailFunctionOutput

    public init(
        name: String,
        execute: @escaping @Sendable (ToolOutputGuardrailData<Context>) async throws -> ToolGuardrailFunctionOutput
    ) {
        self.name = name
        self.execute = execute
    }
}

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

public enum AgentError: Error, Sendable, Equatable {
    case invalidRunConfiguration(message: String)
    case maxTurnsExceeded
    case missingFinalOutput
    case unknownTool(name: String)
    case malformedFunctionCall
    case toolInvocationFailed(name: String)
    case invalidFinalOutput(rawOutput: String, message: String)
}

public struct InputGuardrailTripwireTriggered: Error, Sendable, Equatable {
    public let result: InputGuardrailResult

    public init(result: InputGuardrailResult) {
        self.result = result
    }
}

public struct OutputGuardrailTripwireTriggered<Output: Sendable>: Error, Sendable {
    public let result: OutputGuardrailResult<Output>

    public init(result: OutputGuardrailResult<Output>) {
        self.result = result
    }
}

public struct GuardrailExecutionFailed: Error, Sendable, Equatable {
    public let guardrail: GuardrailMetadata
    public let message: String

    public init(guardrail: GuardrailMetadata, message: String) {
        self.guardrail = guardrail
        self.message = message
    }
}

public struct ToolInputGuardrailTripwireTriggered: Error, Sendable, Equatable {
    public let result: ToolInputGuardrailResult
    public let priorResults: [ToolInputGuardrailResult]

    public init(result: ToolInputGuardrailResult, priorResults: [ToolInputGuardrailResult] = []) {
        self.result = result
        self.priorResults = priorResults
    }
}

public struct ToolOutputGuardrailTripwireTriggered: Error, Sendable, Equatable {
    public let result: ToolOutputGuardrailResult
    public let priorResults: [ToolOutputGuardrailResult]

    public init(result: ToolOutputGuardrailResult, priorResults: [ToolOutputGuardrailResult] = []) {
        self.result = result
        self.priorResults = priorResults
    }
}

public struct ToolGuardrailExecutionFailed: Error, Sendable, Equatable {
    public let guardrail: ToolGuardrailMetadata
    public let message: String

    public init(guardrail: ToolGuardrailMetadata, message: String) {
        self.guardrail = guardrail
        self.message = message
    }
}

public enum AgentError: Error, Sendable, Equatable {
    case maxTurnsExceeded
    case missingFinalOutput
    case unknownTool(name: String)
    case malformedFunctionCall
    case toolInvocationFailed(name: String)
    case invalidFinalOutput(rawOutput: String, message: String)
}

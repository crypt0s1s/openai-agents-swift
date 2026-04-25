public enum AgentError: Error, Sendable, Equatable {
    case maxTurnsExceeded
    case missingFinalOutput
}

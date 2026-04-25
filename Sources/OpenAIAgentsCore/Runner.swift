public actor Runner {
    public init() {}

    public func run<Context: Sendable>(
        _ agent: TextAgent<Context>,
        input: String,
        context: Context,
        maxTurns: Int = 10,
        previousResponseID: String? = nil
    ) async throws -> RunResult<Context, String> {
        guard maxTurns >= 1 else {
            throw AgentError.maxTurnsExceeded
        }

        let request = ModelRequest(
            systemInstructions: agent.instructions,
            input: input,
            previousResponseID: previousResponseID
        )
        let response = try await agent.model.getResponse(request)

        guard let outputText = response.outputText, !outputText.isEmpty else {
            throw AgentError.missingFinalOutput
        }

        return RunResult(
            input: input,
            finalOutput: outputText,
            rawResponses: [response],
            lastResponseID: response.responseID,
            lastAgent: agent,
            contextWrapper: RunContext(context)
        )
    }
}

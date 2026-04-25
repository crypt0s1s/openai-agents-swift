public struct RunResult<Context: Sendable, Output: Sendable>: Sendable {
    public let input: String
    public let finalOutput: Output
    public let rawResponses: [ModelResponse]
    public let newItems: [RunItem]
    public let lastResponseID: String?
    public let lastAgent: Agent<Context, Output>
    public let contextWrapper: RunContext<Context>
    public let inputGuardrailResults: [InputGuardrailResult]
    public let outputGuardrailResults: [OutputGuardrailResult<Output>]

    init(
        input: String,
        finalOutput: Output,
        rawResponses: [ModelResponse],
        newItems: [RunItem],
        lastResponseID: String?,
        lastAgent: Agent<Context, Output>,
        contextWrapper: RunContext<Context>,
        inputGuardrailResults: [InputGuardrailResult] = [],
        outputGuardrailResults: [OutputGuardrailResult<Output>] = []
    ) {
        self.input = input
        self.finalOutput = finalOutput
        self.rawResponses = rawResponses
        self.newItems = newItems
        self.lastResponseID = lastResponseID
        self.lastAgent = lastAgent
        self.contextWrapper = contextWrapper
        self.inputGuardrailResults = inputGuardrailResults
        self.outputGuardrailResults = outputGuardrailResults
    }
}

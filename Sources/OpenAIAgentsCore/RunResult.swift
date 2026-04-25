public struct RunResult<Context: Sendable, Output: Sendable>: Sendable {
    public let input: String?
    public let modelInput: ModelInput
    public let finalOutput: Output
    public let rawResponses: [ModelResponse]
    public let newItems: [RunItem]
    public let lastResponseID: String?
    public let lastAgent: Agent<Context, Output>
    public let contextWrapper: RunContext<Context>
    public let usage: Usage
    public let inputGuardrailResults: [InputGuardrailResult]
    public let outputGuardrailResults: [OutputGuardrailResult<Output>]
    public let toolInputGuardrailResults: [ToolInputGuardrailResult]
    public let toolOutputGuardrailResults: [ToolOutputGuardrailResult]

    init(
        input: String?,
        modelInput: ModelInput,
        finalOutput: Output,
        rawResponses: [ModelResponse],
        newItems: [RunItem],
        lastResponseID: String?,
        lastAgent: Agent<Context, Output>,
        contextWrapper: RunContext<Context>,
        usage: Usage? = nil,
        inputGuardrailResults: [InputGuardrailResult] = [],
        outputGuardrailResults: [OutputGuardrailResult<Output>] = [],
        toolInputGuardrailResults: [ToolInputGuardrailResult] = [],
        toolOutputGuardrailResults: [ToolOutputGuardrailResult] = []
    ) {
        self.input = input
        self.modelInput = modelInput
        self.finalOutput = finalOutput
        self.rawResponses = rawResponses
        self.newItems = newItems
        self.lastResponseID = lastResponseID
        self.lastAgent = lastAgent
        self.contextWrapper = contextWrapper
        self.usage = usage ?? contextWrapper.usage
        self.inputGuardrailResults = inputGuardrailResults
        self.outputGuardrailResults = outputGuardrailResults
        self.toolInputGuardrailResults = toolInputGuardrailResults
        self.toolOutputGuardrailResults = toolOutputGuardrailResults
    }

    public var output: [ModelInputItem] {
        newItems.compactMap(Self.modelInputItem)
    }

    public var history: [ModelInputItem] {
        Self.normalizedInputItems(from: modelInput) + output
    }

    public func toInputList() -> [ModelInputItem] {
        history
    }

    private static func normalizedInputItems(from input: ModelInput) -> [ModelInputItem] {
        switch input {
        case let .text(text):
            [.message(role: "user", content: text)]
        case let .items(items):
            items
        case let .functionCallOutputs(outputs):
            outputs.map { .functionCallOutput(callID: $0.callID, output: $0.output) }
        }
    }

    private static func modelInputItem(from item: RunItem) -> ModelInputItem? {
        switch item {
        case let .messageOutput(message):
            .message(role: "assistant", content: message.text)
        case let .toolCall(call):
            .functionCall(callID: call.callID, name: call.name, arguments: call.arguments)
        case let .toolCallOutput(output):
            .functionCallOutput(callID: output.callID, output: output.output)
        case .hostedToolCall:
            nil
        case let .handoffCall(call):
            .functionCall(callID: call.callID, name: call.name, arguments: call.arguments)
        case let .handoffOutput(output):
            .functionCallOutput(callID: output.callID, output: output.output)
        }
    }
}

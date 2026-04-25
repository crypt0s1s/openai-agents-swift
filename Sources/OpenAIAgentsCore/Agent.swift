public struct Agent<Context: Sendable, Output: Sendable>: Sendable {
    public let name: String
    public let instructions: String?
    public let model: any Model
    public let modelSettings: ModelSettings?
    public let tools: [FunctionTool<Context>]
    public let handoffDescription: String?
    public let handoffs: [Handoff<Context, Output>]
    public let outputSchema: OutputSchema<Output>?
    public let inputGuardrails: [InputGuardrail<Context, Output>]
    public let outputGuardrails: [OutputGuardrail<Context, Output>]

    public init(
        name: String,
        instructions: String? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        tools: [FunctionTool<Context>] = [],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, Output>] = [],
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        outputSchema: OutputSchema<Output>
    ) {
        self.name = name
        self.instructions = instructions
        self.model = model
        self.modelSettings = modelSettings
        self.tools = tools
        self.handoffDescription = handoffDescription
        self.handoffs = handoffs
        self.inputGuardrails = inputGuardrails
        self.outputGuardrails = outputGuardrails
        self.outputSchema = outputSchema
    }
}

public typealias TextAgent<Context: Sendable> = Agent<Context, String>

public extension Agent where Output == String {
    init(
        name: String,
        instructions: String? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        tools: [FunctionTool<Context>] = [],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, String>] = [],
        inputGuardrails: [InputGuardrail<Context, String>] = [],
        outputGuardrails: [OutputGuardrail<Context, String>] = []
    ) {
        self.name = name
        self.instructions = instructions
        self.model = model
        self.modelSettings = modelSettings
        self.tools = tools
        self.handoffDescription = handoffDescription
        self.handoffs = handoffs
        self.inputGuardrails = inputGuardrails
        self.outputGuardrails = outputGuardrails
        self.outputSchema = nil
    }
}

import Foundation

public enum ToolUseBehavior: Sendable, Equatable {
    case runLLMAgain
    case stopOnFirstTool
    case stopAtToolNames(Set<String>)
}

public struct Agent<Context: Sendable, Output: Sendable>: Sendable {
    internal let identity: UUID
    internal let instructionResolver: AgentInstructions<Context, Output>
    public let name: String
    public let instructions: String?
    public let model: any Model
    public let modelSettings: ModelSettings?
    public let resetToolChoice: Bool
    public let toolUseBehavior: ToolUseBehavior
    public let tools: [FunctionTool<Context>]
    public let handoffDescription: String?
    public let handoffs: [Handoff<Context, Output>]
    public let outputSchema: OutputSchema<Output>?
    public let inputGuardrails: [InputGuardrail<Context, Output>]
    public let outputGuardrails: [OutputGuardrail<Context, Output>]
    public let hooks: AgentHooks<Context, Output>?

    public init(
        name: String,
        instructions: String? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [FunctionTool<Context>] = [],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, Output>] = [],
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: AgentHooks<Context, Output>? = nil,
        outputSchema: OutputSchema<Output>
    ) {
        identity = UUID()
        instructionResolver = AgentInstructions(staticInstructions: instructions)
        self.name = name
        self.instructions = instructions
        self.model = model
        self.modelSettings = modelSettings
        self.resetToolChoice = resetToolChoice
        self.toolUseBehavior = toolUseBehavior
        self.tools = tools
        self.handoffDescription = handoffDescription
        self.handoffs = handoffs
        self.inputGuardrails = inputGuardrails
        self.outputGuardrails = outputGuardrails
        self.hooks = hooks
        self.outputSchema = outputSchema
    }

    public init(
        name: String,
        dynamicInstructions: @escaping @Sendable (
            RunContext<Context>,
            Agent<Context, Output>
        ) async throws -> String?,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [FunctionTool<Context>] = [],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, Output>] = [],
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: AgentHooks<Context, Output>? = nil,
        outputSchema: OutputSchema<Output>
    ) {
        identity = UUID()
        instructionResolver = AgentInstructions(dynamicInstructions)
        self.name = name
        instructions = nil
        self.model = model
        self.modelSettings = modelSettings
        self.resetToolChoice = resetToolChoice
        self.toolUseBehavior = toolUseBehavior
        self.tools = tools
        self.handoffDescription = handoffDescription
        self.handoffs = handoffs
        self.inputGuardrails = inputGuardrails
        self.outputGuardrails = outputGuardrails
        self.hooks = hooks
        self.outputSchema = outputSchema
    }
}

internal struct AgentInstructions<Context: Sendable, Output: Sendable>: Sendable {
    private let resolver: @Sendable (RunContext<Context>, Agent<Context, Output>) async throws -> String?

    init(staticInstructions: String?) {
        resolver = { _, _ in staticInstructions }
    }

    init(
        _ resolver: @escaping @Sendable (
            RunContext<Context>,
            Agent<Context, Output>
        ) async throws -> String?
    ) {
        self.resolver = resolver
    }

    func resolve(
        context: RunContext<Context>,
        agent: Agent<Context, Output>
    ) async throws -> String? {
        try await resolver(context, agent)
    }
}

public typealias TextAgent<Context: Sendable> = Agent<Context, String>

public extension Agent where Output == String {
    init(
        name: String,
        instructions: String? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [FunctionTool<Context>] = [],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, String>] = [],
        inputGuardrails: [InputGuardrail<Context, String>] = [],
        outputGuardrails: [OutputGuardrail<Context, String>] = [],
        hooks: AgentHooks<Context, String>? = nil
    ) {
        identity = UUID()
        instructionResolver = AgentInstructions(staticInstructions: instructions)
        self.name = name
        self.instructions = instructions
        self.model = model
        self.modelSettings = modelSettings
        self.resetToolChoice = resetToolChoice
        self.toolUseBehavior = toolUseBehavior
        self.tools = tools
        self.handoffDescription = handoffDescription
        self.handoffs = handoffs
        self.inputGuardrails = inputGuardrails
        self.outputGuardrails = outputGuardrails
        self.hooks = hooks
        self.outputSchema = nil
    }

    init(
        name: String,
        dynamicInstructions: @escaping @Sendable (
            RunContext<Context>,
            Agent<Context, String>
        ) async throws -> String?,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [FunctionTool<Context>] = [],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, String>] = [],
        inputGuardrails: [InputGuardrail<Context, String>] = [],
        outputGuardrails: [OutputGuardrail<Context, String>] = [],
        hooks: AgentHooks<Context, String>? = nil
    ) {
        identity = UUID()
        instructionResolver = AgentInstructions(dynamicInstructions)
        self.name = name
        instructions = nil
        self.model = model
        self.modelSettings = modelSettings
        self.resetToolChoice = resetToolChoice
        self.toolUseBehavior = toolUseBehavior
        self.tools = tools
        self.handoffDescription = handoffDescription
        self.handoffs = handoffs
        self.inputGuardrails = inputGuardrails
        self.outputGuardrails = outputGuardrails
        self.hooks = hooks
        outputSchema = nil
    }
}

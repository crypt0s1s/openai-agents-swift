import Foundation

public enum ToolUseBehavior: Sendable, Equatable {
    case runLLMAgain
    case stopOnFirstTool
    case stopAtToolNames(Set<String>)
}

public struct Agent<Context: Sendable, Output: Sendable>: Sendable {
    internal let identity: UUID
    internal let instructionResolver: AgentInstructions<Context, Output>
    internal let promptResolver: AgentPrompt<Context, Output>
    public let name: String
    public let instructions: String?
    public let prompt: Prompt?
    public let model: any Model
    public let modelSettings: ModelSettings?
    public let resetToolChoice: Bool
    public let toolUseBehavior: ToolUseBehavior
    public let tools: [AgentTool<Context>]
    public let handoffDescription: String?
    public let handoffs: [Handoff<Context, Output>]
    public let outputSchema: OutputSchema<Output>?
    public let inputGuardrails: [InputGuardrail<Context, Output>]
    public let outputGuardrails: [OutputGuardrail<Context, Output>]
    public let hooks: AgentHooks<Context, Output>?

    public init(
        name: String,
        instructions: String? = nil,
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, Output>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [AgentTool<Context>] = [],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, Output>] = [],
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: AgentHooks<Context, Output>? = nil,
        outputSchema: OutputSchema<Output>
    ) {
        identity = UUID()
        instructionResolver = AgentInstructions(staticInstructions: instructions)
        promptResolver = AgentPrompt(staticPrompt: prompt, dynamicPrompt: dynamicPrompt)
        self.name = name
        self.instructions = instructions
        self.prompt = prompt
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
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, Output>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [AgentTool<Context>] = [],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, Output>] = [],
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: AgentHooks<Context, Output>? = nil,
        outputSchema: OutputSchema<Output>
    ) {
        identity = UUID()
        instructionResolver = AgentInstructions(dynamicInstructions)
        promptResolver = AgentPrompt(staticPrompt: prompt, dynamicPrompt: dynamicPrompt)
        self.name = name
        instructions = nil
        self.prompt = prompt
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

public extension Agent {
    @_disfavoredOverload
    init(
        name: String,
        instructions: String? = nil,
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, Output>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [FunctionTool<Context>],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, Output>] = [],
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: AgentHooks<Context, Output>? = nil,
        outputSchema: OutputSchema<Output>
    ) {
        self.init(
            name: name,
            instructions: instructions,
            prompt: prompt,
            dynamicPrompt: dynamicPrompt,
            model: model,
            modelSettings: modelSettings,
            resetToolChoice: resetToolChoice,
            toolUseBehavior: toolUseBehavior,
            tools: tools.map(AgentTool.function),
            handoffDescription: handoffDescription,
            handoffs: handoffs,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks,
            outputSchema: outputSchema
        )
    }

    @_disfavoredOverload
    init(
        name: String,
        dynamicInstructions: @escaping @Sendable (
            RunContext<Context>,
            Agent<Context, Output>
        ) async throws -> String?,
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, Output>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [FunctionTool<Context>],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, Output>] = [],
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: AgentHooks<Context, Output>? = nil,
        outputSchema: OutputSchema<Output>
    ) {
        self.init(
            name: name,
            dynamicInstructions: dynamicInstructions,
            prompt: prompt,
            dynamicPrompt: dynamicPrompt,
            model: model,
            modelSettings: modelSettings,
            resetToolChoice: resetToolChoice,
            toolUseBehavior: toolUseBehavior,
            tools: tools.map(AgentTool.function),
            handoffDescription: handoffDescription,
            handoffs: handoffs,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks,
            outputSchema: outputSchema
        )
    }

    init(
        name: String,
        instructions: String? = nil,
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, Output>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        functionTools: [FunctionTool<Context>],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, Output>] = [],
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: AgentHooks<Context, Output>? = nil,
        outputSchema: OutputSchema<Output>
    ) {
        self.init(
            name: name,
            instructions: instructions,
            prompt: prompt,
            dynamicPrompt: dynamicPrompt,
            model: model,
            modelSettings: modelSettings,
            resetToolChoice: resetToolChoice,
            toolUseBehavior: toolUseBehavior,
            tools: functionTools.map(AgentTool.function),
            handoffDescription: handoffDescription,
            handoffs: handoffs,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks,
            outputSchema: outputSchema
        )
    }

    init(
        name: String,
        dynamicInstructions: @escaping @Sendable (
            RunContext<Context>,
            Agent<Context, Output>
        ) async throws -> String?,
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, Output>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        functionTools: [FunctionTool<Context>],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, Output>] = [],
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: AgentHooks<Context, Output>? = nil,
        outputSchema: OutputSchema<Output>
    ) {
        self.init(
            name: name,
            dynamicInstructions: dynamicInstructions,
            prompt: prompt,
            dynamicPrompt: dynamicPrompt,
            model: model,
            modelSettings: modelSettings,
            resetToolChoice: resetToolChoice,
            toolUseBehavior: toolUseBehavior,
            tools: functionTools.map(AgentTool.function),
            handoffDescription: handoffDescription,
            handoffs: handoffs,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks,
            outputSchema: outputSchema
        )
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

internal struct AgentPrompt<Context: Sendable, Output: Sendable>: Sendable {
    private let staticPrompt: Prompt?
    private let dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, Output>) async throws -> Prompt?)?

    init(
        staticPrompt: Prompt?,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, Output>) async throws -> Prompt?)?
    ) {
        self.staticPrompt = staticPrompt
        self.dynamicPrompt = dynamicPrompt
    }

    func resolve(
        context: RunContext<Context>,
        agent: Agent<Context, Output>
    ) async throws -> Prompt? {
        if let dynamicPrompt {
            return try await dynamicPrompt(context, agent)
        }
        return staticPrompt
    }
}

public typealias TextAgent<Context: Sendable> = Agent<Context, String>

public extension Agent where Output == String {
    @_disfavoredOverload
    init(
        name: String,
        instructions: String? = nil,
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, String>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [FunctionTool<Context>],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, String>] = [],
        inputGuardrails: [InputGuardrail<Context, String>] = [],
        outputGuardrails: [OutputGuardrail<Context, String>] = [],
        hooks: AgentHooks<Context, String>? = nil
    ) {
        self.init(
            name: name,
            instructions: instructions,
            prompt: prompt,
            dynamicPrompt: dynamicPrompt,
            model: model,
            modelSettings: modelSettings,
            resetToolChoice: resetToolChoice,
            toolUseBehavior: toolUseBehavior,
            tools: tools.map(AgentTool.function),
            handoffDescription: handoffDescription,
            handoffs: handoffs,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks
        )
    }

    @_disfavoredOverload
    init(
        name: String,
        dynamicInstructions: @escaping @Sendable (
            RunContext<Context>,
            Agent<Context, String>
        ) async throws -> String?,
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, String>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [FunctionTool<Context>],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, String>] = [],
        inputGuardrails: [InputGuardrail<Context, String>] = [],
        outputGuardrails: [OutputGuardrail<Context, String>] = [],
        hooks: AgentHooks<Context, String>? = nil
    ) {
        self.init(
            name: name,
            dynamicInstructions: dynamicInstructions,
            prompt: prompt,
            dynamicPrompt: dynamicPrompt,
            model: model,
            modelSettings: modelSettings,
            resetToolChoice: resetToolChoice,
            toolUseBehavior: toolUseBehavior,
            tools: tools.map(AgentTool.function),
            handoffDescription: handoffDescription,
            handoffs: handoffs,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks
        )
    }

    init(
        name: String,
        instructions: String? = nil,
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, String>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        functionTools: [FunctionTool<Context>],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, String>] = [],
        inputGuardrails: [InputGuardrail<Context, String>] = [],
        outputGuardrails: [OutputGuardrail<Context, String>] = [],
        hooks: AgentHooks<Context, String>? = nil
    ) {
        self.init(
            name: name,
            instructions: instructions,
            prompt: prompt,
            dynamicPrompt: dynamicPrompt,
            model: model,
            modelSettings: modelSettings,
            resetToolChoice: resetToolChoice,
            toolUseBehavior: toolUseBehavior,
            tools: functionTools.map(AgentTool.function),
            handoffDescription: handoffDescription,
            handoffs: handoffs,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks
        )
    }

    init(
        name: String,
        dynamicInstructions: @escaping @Sendable (
            RunContext<Context>,
            Agent<Context, String>
        ) async throws -> String?,
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, String>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        functionTools: [FunctionTool<Context>],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, String>] = [],
        inputGuardrails: [InputGuardrail<Context, String>] = [],
        outputGuardrails: [OutputGuardrail<Context, String>] = [],
        hooks: AgentHooks<Context, String>? = nil
    ) {
        self.init(
            name: name,
            dynamicInstructions: dynamicInstructions,
            prompt: prompt,
            dynamicPrompt: dynamicPrompt,
            model: model,
            modelSettings: modelSettings,
            resetToolChoice: resetToolChoice,
            toolUseBehavior: toolUseBehavior,
            tools: functionTools.map(AgentTool.function),
            handoffDescription: handoffDescription,
            handoffs: handoffs,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks
        )
    }

    init(
        name: String,
        instructions: String? = nil,
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, String>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [AgentTool<Context>] = [],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, String>] = [],
        inputGuardrails: [InputGuardrail<Context, String>] = [],
        outputGuardrails: [OutputGuardrail<Context, String>] = [],
        hooks: AgentHooks<Context, String>? = nil
    ) {
        identity = UUID()
        instructionResolver = AgentInstructions(staticInstructions: instructions)
        promptResolver = AgentPrompt(staticPrompt: prompt, dynamicPrompt: dynamicPrompt)
        self.name = name
        self.instructions = instructions
        self.prompt = prompt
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
        prompt: Prompt? = nil,
        dynamicPrompt: (@Sendable (RunContext<Context>, Agent<Context, String>) async throws -> Prompt?)? = nil,
        model: any Model,
        modelSettings: ModelSettings? = nil,
        resetToolChoice: Bool = true,
        toolUseBehavior: ToolUseBehavior = .runLLMAgain,
        tools: [AgentTool<Context>] = [],
        handoffDescription: String? = nil,
        handoffs: [Handoff<Context, String>] = [],
        inputGuardrails: [InputGuardrail<Context, String>] = [],
        outputGuardrails: [OutputGuardrail<Context, String>] = [],
        hooks: AgentHooks<Context, String>? = nil
    ) {
        identity = UUID()
        instructionResolver = AgentInstructions(dynamicInstructions)
        promptResolver = AgentPrompt(staticPrompt: prompt, dynamicPrompt: dynamicPrompt)
        self.name = name
        instructions = nil
        self.prompt = prompt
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

    func asTool(
        name: String? = nil,
        description: String,
        isEnabled: @escaping @Sendable (RunContext<Context>) async -> Bool = { _ in true },
        runner: Runner? = nil,
        maxTurns: Int = 10
    ) throws -> FunctionTool<Context> {
        try asTool(
            name: name,
            description: description,
            isEnabled: isEnabled,
            runner: runner,
            maxTurns: maxTurns
        ) { result in
            result.finalOutput
        }
    }
}

public extension Agent {
    func asTool(
        name: String? = nil,
        description: String,
        isEnabled: @escaping @Sendable (RunContext<Context>) async -> Bool = { _ in true },
        runner: Runner? = nil,
        maxTurns: Int = 10,
        outputExtractor: @escaping @Sendable (RunResult<Context, Output>) async throws -> String
    ) throws -> FunctionTool<Context> {
        let sanitizedName = sanitizedAgentToolName(from: self.name)
        let toolName = name ?? sanitizedName.name
        guard !toolName.isEmpty else {
            throw AgentError.invalidRunConfiguration(message: "Agent tool name cannot be empty.")
        }
        if name == nil && !sanitizedName.hasFunctionSafeCharacter {
            throw AgentError.invalidRunConfiguration(
                message: "Agent tool name must contain at least one ASCII letter, digit, or underscore."
            )
        }

        return FunctionTool<Context>(
            name: toolName,
            description: description,
            parameters: agentToolInputSchema,
            strict: true,
            isEnabled: isEnabled
        ) { contextWrapper, arguments in
            let input = try decodeAgentToolInput(arguments)
            let nestedRunner = runner ?? Runner()
            let result = try await nestedRunner.run(
                self,
                input: input.input,
                context: contextWrapper.context,
                maxTurns: maxTurns
            )
            return try await outputExtractor(result)
        }
    }
}

private struct AgentToolInput {
    let input: String
}

private let agentToolInputSchema: JSONSchema = [
    "type": .string("object"),
    "properties": .object([
        "input": .object([
            "type": .string("string"),
        ]),
    ]),
    "required": .array([
        .string("input"),
    ]),
    "additionalProperties": .bool(false),
]

private func sanitizedAgentToolName(from name: String) -> (name: String, hasFunctionSafeCharacter: Bool) {
    var hasFunctionSafeCharacter = false
    let lowercased = name.lowercased()
    let scalars = lowercased.unicodeScalars.map { scalar -> UnicodeScalar in
        if scalar == " " || scalar == "\t" || scalar == "\n" || scalar == "\r" {
            return "_"
        }
        if
            ("a"..."z").contains(scalar)
            || ("0"..."9").contains(scalar)
            || scalar == "_"
        {
            hasFunctionSafeCharacter = true
            return scalar
        }
        return "_"
    }
    return (String(String.UnicodeScalarView(scalars)), hasFunctionSafeCharacter)
}

private func decodeAgentToolInput(_ arguments: String) throws -> AgentToolInput {
    guard let data = arguments.data(using: .utf8) else {
        throw AgentError.invalidRunConfiguration(message: "Agent tool input must be valid UTF-8 JSON.")
    }
    do {
        let object = try JSONDecoder().decode([String: JSONValue].self, from: data)
        guard object.count == 1, case .string(let input)? = object["input"] else {
            throw AgentError.invalidRunConfiguration(
                message: "Agent tool arguments must be a JSON object with a string input field."
            )
        }
        return AgentToolInput(input: input)
    } catch {
        throw AgentError.invalidRunConfiguration(
            message: "Agent tool arguments must be a JSON object with a string input field."
        )
    }
}

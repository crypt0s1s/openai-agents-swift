public struct FunctionTool<Context: Sendable>: Sendable {
    public let name: String
    public let description: String?
    public let parameters: JSONSchema
    public let strict: Bool
    public let isEnabled: @Sendable (RunContext<Context>) async -> Bool
    public let inputGuardrails: [ToolInputGuardrail<Context>]
    public let outputGuardrails: [ToolOutputGuardrail<Context>]
    public let invoke: @Sendable (RunContext<Context>, String) async throws -> String

    public init(
        name: String,
        description: String? = nil,
        parameters: JSONSchema,
        strict: Bool = true,
        isEnabled: @escaping @Sendable (RunContext<Context>) async -> Bool,
        inputGuardrails: [ToolInputGuardrail<Context>] = [],
        outputGuardrails: [ToolOutputGuardrail<Context>] = [],
        invoke: @escaping @Sendable (RunContext<Context>, String) async throws -> String
    ) {
        self.name = name
        self.description = description
        self.parameters = parameters
        self.strict = strict
        self.isEnabled = isEnabled
        self.inputGuardrails = inputGuardrails
        self.outputGuardrails = outputGuardrails
        self.invoke = invoke
    }

    public init(
        name: String,
        description: String? = nil,
        parameters: JSONSchema,
        strict: Bool = true,
        isEnabled: Bool = true,
        inputGuardrails: [ToolInputGuardrail<Context>] = [],
        outputGuardrails: [ToolOutputGuardrail<Context>] = [],
        invoke: @escaping @Sendable (RunContext<Context>, String) async throws -> String
    ) {
        self.init(
            name: name,
            description: description,
            parameters: parameters,
            strict: strict,
            isEnabled: { _ in isEnabled },
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            invoke: invoke
        )
    }
}

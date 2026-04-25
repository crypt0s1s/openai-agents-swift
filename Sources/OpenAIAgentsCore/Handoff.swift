public let emptyStrictObjectSchema: JSONSchema = [
    "type": .string("object"),
    "properties": .object([:]),
    "required": .array([]),
    "additionalProperties": .bool(false),
]

public struct Handoff<Context: Sendable, Output: Sendable>: Sendable {
    public let toolName: String
    public let toolDescription: String
    public let inputSchema: JSONSchema
    public let strict: Bool
    public let agentName: String
    public let isEnabled: @Sendable (RunContext<Context>, Agent<Context, Output>) async -> Bool
    public let invoke: @Sendable (RunContext<Context>, String) async throws -> Agent<Context, Output>

    public init(
        agent: Agent<Context, Output>,
        toolName: String? = nil,
        toolDescription: String? = nil,
        inputSchema: JSONSchema = emptyStrictObjectSchema,
        strict: Bool = true,
        isEnabled: Bool = true
    ) {
        self.toolName = toolName ?? Handoff.defaultToolName(agentName: agent.name)
        self.toolDescription = toolDescription ?? Handoff.defaultToolDescription(agent: agent)
        self.inputSchema = inputSchema
        self.strict = strict
        self.agentName = agent.name
        self.isEnabled = { _, _ in isEnabled }
        self.invoke = { _, _ in agent }
    }

    public init(
        toolName: String,
        toolDescription: String,
        inputSchema: JSONSchema = emptyStrictObjectSchema,
        strict: Bool = true,
        agentName: String,
        isEnabled: @escaping @Sendable (RunContext<Context>, Agent<Context, Output>) async -> Bool,
        invoke: @escaping @Sendable (RunContext<Context>, String) async throws -> Agent<Context, Output>
    ) {
        self.toolName = toolName
        self.toolDescription = toolDescription
        self.inputSchema = inputSchema
        self.strict = strict
        self.agentName = agentName
        self.isEnabled = isEnabled
        self.invoke = invoke
    }

    static func defaultToolName(agentName: String) -> String {
        let characters = agentName.lowercased().map { character -> Character in
            if character.isLetter || character.isNumber {
                return character
            }
            return "_"
        }
        let collapsed = String(characters).split(separator: "_").joined(separator: "_")
        return "transfer_to_\(collapsed)"
    }

    static func defaultToolDescription(agent: Agent<Context, Output>) -> String {
        var description = "Handoff to the \(agent.name) agent to handle the request."
        if let handoffDescription = agent.handoffDescription, !handoffDescription.isEmpty {
            description += " \(handoffDescription)"
        }
        return description
    }
}

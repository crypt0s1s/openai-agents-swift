public struct Agent<Context: Sendable, Output: Sendable>: Sendable {
    public let name: String
    public let instructions: String?
    public let model: any Model
    public let tools: [FunctionTool<Context>]
    public let outputSchema: OutputSchema<Output>?

    public init(
        name: String,
        instructions: String? = nil,
        model: any Model,
        tools: [FunctionTool<Context>] = [],
        outputSchema: OutputSchema<Output>
    ) {
        self.name = name
        self.instructions = instructions
        self.model = model
        self.tools = tools
        self.outputSchema = outputSchema
    }
}

public typealias TextAgent<Context: Sendable> = Agent<Context, String>

public extension Agent where Output == String {
    init(
        name: String,
        instructions: String? = nil,
        model: any Model,
        tools: [FunctionTool<Context>] = []
    ) {
        self.name = name
        self.instructions = instructions
        self.model = model
        self.tools = tools
        self.outputSchema = nil
    }
}

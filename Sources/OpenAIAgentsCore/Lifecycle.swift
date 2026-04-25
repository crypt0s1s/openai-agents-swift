public struct RunHooks<Context: Sendable, Output: Sendable>: Sendable {
    public let onAgentStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, [ModelInputItem]) async throws -> Void)?
    public let onAgentEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, Output) async throws -> Void)?
    public let onLLMStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, ModelRequest) async throws -> Void)?
    public let onLLMEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, ModelResponse) async throws -> Void)?
    public let onToolStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, FunctionTool<Context>, ToolCallItem) async throws -> Void)?
    public let onToolEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, FunctionTool<Context>, ToolCallItem, String) async throws -> Void)?
    public let onHandoff: (@Sendable (RunContext<Context>, Agent<Context, Output>, Agent<Context, Output>) async throws -> Void)?

    public init(
        onAgentStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, [ModelInputItem]) async throws -> Void)? = nil,
        onAgentEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, Output) async throws -> Void)? = nil,
        onLLMStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, ModelRequest) async throws -> Void)? = nil,
        onLLMEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, ModelResponse) async throws -> Void)? = nil,
        onToolStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, FunctionTool<Context>, ToolCallItem) async throws -> Void)? = nil,
        onToolEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, FunctionTool<Context>, ToolCallItem, String) async throws -> Void)? = nil,
        onHandoff: (@Sendable (RunContext<Context>, Agent<Context, Output>, Agent<Context, Output>) async throws -> Void)? = nil
    ) {
        self.onAgentStart = onAgentStart
        self.onAgentEnd = onAgentEnd
        self.onLLMStart = onLLMStart
        self.onLLMEnd = onLLMEnd
        self.onToolStart = onToolStart
        self.onToolEnd = onToolEnd
        self.onHandoff = onHandoff
    }
}

public struct AgentHooks<Context: Sendable, Output: Sendable>: Sendable {
    public let onStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, [ModelInputItem]) async throws -> Void)?
    public let onEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, Output) async throws -> Void)?
    public let onLLMStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, ModelRequest) async throws -> Void)?
    public let onLLMEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, ModelResponse) async throws -> Void)?
    public let onToolStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, FunctionTool<Context>, ToolCallItem) async throws -> Void)?
    public let onToolEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, FunctionTool<Context>, ToolCallItem, String) async throws -> Void)?
    public let onHandoff: (@Sendable (RunContext<Context>, Agent<Context, Output>, Agent<Context, Output>) async throws -> Void)?

    public init(
        onStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, [ModelInputItem]) async throws -> Void)? = nil,
        onEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, Output) async throws -> Void)? = nil,
        onLLMStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, ModelRequest) async throws -> Void)? = nil,
        onLLMEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, ModelResponse) async throws -> Void)? = nil,
        onToolStart: (@Sendable (RunContext<Context>, Agent<Context, Output>, FunctionTool<Context>, ToolCallItem) async throws -> Void)? = nil,
        onToolEnd: (@Sendable (RunContext<Context>, Agent<Context, Output>, FunctionTool<Context>, ToolCallItem, String) async throws -> Void)? = nil,
        onHandoff: (@Sendable (RunContext<Context>, Agent<Context, Output>, Agent<Context, Output>) async throws -> Void)? = nil
    ) {
        self.onStart = onStart
        self.onEnd = onEnd
        self.onLLMStart = onLLMStart
        self.onLLMEnd = onLLMEnd
        self.onToolStart = onToolStart
        self.onToolEnd = onToolEnd
        self.onHandoff = onHandoff
    }
}

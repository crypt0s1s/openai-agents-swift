public protocol Model: Sendable {
    func getResponse(_ request: ModelRequest) async throws -> ModelResponse
    func streamResponse(_ request: ModelRequest) -> AsyncThrowingStream<ModelStreamEvent, Error>
}

public extension Model {
    func streamResponse(_ request: ModelRequest) -> AsyncThrowingStream<ModelStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let response = try await getResponse(request)
                    continuation.yield(.completed(response))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}

public enum ModelStreamEvent: Sendable {
    case raw(type: String, data: any Sendable)
    case textDelta(String)
    case completed(ModelResponse)
}

public enum ModelInput: Sendable, Equatable {
    case text(String)
    case items([ModelInputItem])
    case functionCallOutputs([FunctionCallOutput])
}

public enum ModelInputItem: Sendable, Equatable {
    case message(role: String, content: String)
    case contentMessage(role: String, content: [ModelInputContent])
    case functionCall(callID: String, name: String, arguments: String)
    case functionCallOutput(callID: String, output: String)
    case mcpApprovalResponse(approvalRequestID: String, approve: Bool, reason: String? = nil)
}

public enum ModelInputContent: Sendable, Equatable {
    case text(String)
    case image(ModelInputImage)
    case file(ModelInputFile)
}

public struct ModelInputImage: Sendable, Equatable {
    public let imageURL: String?
    public let fileID: String?
    public let detail: ModelInputDetail?

    public init(imageURL: String? = nil, fileID: String? = nil, detail: ModelInputDetail? = nil) {
        self.imageURL = imageURL
        self.fileID = fileID
        self.detail = detail
    }
}

public struct ModelInputFile: Sendable, Equatable {
    public let fileData: String?
    public let fileURL: String?
    public let fileID: String?
    public let filename: String?
    public let detail: ModelInputDetail?

    public init(
        fileData: String? = nil,
        fileURL: String? = nil,
        fileID: String? = nil,
        filename: String? = nil,
        detail: ModelInputDetail? = nil
    ) {
        self.fileData = fileData
        self.fileURL = fileURL
        self.fileID = fileID
        self.filename = filename
        self.detail = detail
    }
}

public enum ModelInputDetail: String, Sendable, Equatable {
    case low
    case high
    case auto
}

public struct FunctionCall: Sendable, Equatable {
    public let callID: String?
    public let name: String?
    public let arguments: String?

    public init(callID: String?, name: String?, arguments: String?) {
        self.callID = callID
        self.name = name
        self.arguments = arguments
    }
}

public struct FunctionCallOutput: Sendable, Equatable {
    public let callID: String
    public let output: String

    public init(callID: String, output: String) {
        self.callID = callID
        self.output = output
    }
}

public enum ModelTool: Sendable, Equatable {
    case function(name: String, description: String?, parameters: JSONSchema, strict: Bool)
    case fileSearch(FileSearchTool)
    case webSearch(WebSearchTool)
    case codeInterpreter(CodeInterpreterTool)
    case imageGeneration(ImageGenerationTool)
    case mcp(MCPTool)
}

public struct HostedToolCall: Sendable, Equatable {
    public let id: String?
    public let type: String?
    public let status: String?
    public let serverLabel: String?
    public let approvalRequestID: String?
    public let error: String?
    public let name: String?
    public let arguments: String?
    public let result: String?
    public let output: String?

    public init(
        id: String? = nil,
        type: String? = nil,
        status: String? = nil,
        serverLabel: String? = nil,
        approvalRequestID: String? = nil,
        error: String? = nil,
        name: String? = nil,
        arguments: String? = nil,
        result: String? = nil,
        output: String? = nil
    ) {
        self.id = id
        self.type = type
        self.status = status
        self.serverLabel = serverLabel
        self.approvalRequestID = approvalRequestID
        self.error = error
        self.name = name
        self.arguments = arguments
        self.result = result
        self.output = output
    }
}

public enum ModelRequestInclude: Sendable, Equatable {
    case fileSearchResults
    case webSearchActionSources
}

public struct ModelOutputFormat: Sendable, Equatable {
    public let name: String
    public let description: String?
    public let schema: JSONSchema
    public let strict: Bool

    public init(
        name: String,
        description: String? = nil,
        schema: JSONSchema,
        strict: Bool = true
    ) {
        self.name = name
        self.description = description
        self.schema = schema
        self.strict = strict
    }
}

public enum PromptToolPolicy: Sendable, Equatable {
    case allowPromptSuppliedTools
    case overridePromptTools
}

public struct ModelRequest: Sendable, Equatable {
    public let systemInstructions: String?
    public let prompt: Prompt?
    public let input: ModelInput
    public let previousResponseID: String?
    public let conversationID: String?
    public let tools: [ModelTool]
    public let promptToolPolicy: PromptToolPolicy
    public let include: [ModelRequestInclude]
    public let outputFormat: ModelOutputFormat?
    public let modelSettings: ModelSettings

    public init(
        systemInstructions: String? = nil,
        prompt: Prompt? = nil,
        input: ModelInput,
        previousResponseID: String? = nil,
        conversationID: String? = nil,
        tools: [ModelTool] = [],
        promptToolPolicy: PromptToolPolicy = .allowPromptSuppliedTools,
        include: [ModelRequestInclude] = [],
        outputFormat: ModelOutputFormat? = nil,
        modelSettings: ModelSettings = ModelSettings()
    ) {
        self.systemInstructions = systemInstructions
        self.prompt = prompt
        self.input = input
        self.previousResponseID = previousResponseID
        self.conversationID = conversationID
        self.tools = tools
        self.promptToolPolicy = promptToolPolicy
        self.include = include
        self.outputFormat = outputFormat
        self.modelSettings = modelSettings
    }

    public init(
        systemInstructions: String? = nil,
        prompt: Prompt? = nil,
        input: String,
        previousResponseID: String? = nil,
        conversationID: String? = nil,
        tools: [ModelTool] = [],
        promptToolPolicy: PromptToolPolicy = .allowPromptSuppliedTools,
        include: [ModelRequestInclude] = [],
        outputFormat: ModelOutputFormat? = nil,
        modelSettings: ModelSettings = ModelSettings()
    ) {
        self.init(
            systemInstructions: systemInstructions,
            prompt: prompt,
            input: .text(input),
            previousResponseID: previousResponseID,
            conversationID: conversationID,
            tools: tools,
            promptToolPolicy: promptToolPolicy,
            include: include,
            outputFormat: outputFormat,
            modelSettings: modelSettings
        )
    }
}

public struct ModelResponse: Sendable, Equatable {
    public let responseID: String?
    public let outputText: String?
    public let functionCalls: [FunctionCall]
    public let hostedToolCalls: [HostedToolCall]
    public let usage: Usage

    public init(
        responseID: String? = nil,
        outputText: String? = nil,
        functionCalls: [FunctionCall] = [],
        hostedToolCalls: [HostedToolCall] = [],
        usage: Usage = Usage()
    ) {
        self.responseID = responseID
        self.outputText = outputText
        self.functionCalls = functionCalls
        self.hostedToolCalls = hostedToolCalls
        self.usage = usage
    }
}

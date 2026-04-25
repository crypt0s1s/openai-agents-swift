public protocol Model: Sendable {
    func getResponse(_ request: ModelRequest) async throws -> ModelResponse
}

public enum ModelInput: Sendable, Equatable {
    case text(String)
    case functionCallOutputs([FunctionCallOutput])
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
}

public struct ModelRequest: Sendable, Equatable {
    public let systemInstructions: String?
    public let input: ModelInput
    public let previousResponseID: String?
    public let tools: [ModelTool]

    public init(
        systemInstructions: String? = nil,
        input: ModelInput,
        previousResponseID: String? = nil,
        tools: [ModelTool] = []
    ) {
        self.systemInstructions = systemInstructions
        self.input = input
        self.previousResponseID = previousResponseID
        self.tools = tools
    }

    public init(
        systemInstructions: String? = nil,
        input: String,
        previousResponseID: String? = nil,
        tools: [ModelTool] = []
    ) {
        self.init(
            systemInstructions: systemInstructions,
            input: .text(input),
            previousResponseID: previousResponseID,
            tools: tools
        )
    }
}

public struct ModelResponse: Sendable, Equatable {
    public let responseID: String?
    public let outputText: String?
    public let functionCalls: [FunctionCall]

    public init(responseID: String? = nil, outputText: String? = nil, functionCalls: [FunctionCall] = []) {
        self.responseID = responseID
        self.outputText = outputText
        self.functionCalls = functionCalls
    }
}

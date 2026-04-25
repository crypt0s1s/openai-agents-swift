public protocol Model: Sendable {
    func getResponse(_ request: ModelRequest) async throws -> ModelResponse
}

public struct ModelRequest: Sendable, Equatable {
    public let systemInstructions: String?
    public let input: String
    public let previousResponseID: String?

    public init(
        systemInstructions: String? = nil,
        input: String,
        previousResponseID: String? = nil
    ) {
        self.systemInstructions = systemInstructions
        self.input = input
        self.previousResponseID = previousResponseID
    }
}

public struct ModelResponse: Sendable, Equatable {
    public let responseID: String?
    public let outputText: String?

    public init(responseID: String? = nil, outputText: String? = nil) {
        self.responseID = responseID
        self.outputText = outputText
    }
}

public struct Prompt: Sendable, Equatable {
    public let id: String
    public let version: String?
    public let variables: [String: PromptVariable]

    public init(
        id: String,
        version: String? = nil,
        variables: [String: PromptVariable] = [:]
    ) {
        self.id = id
        self.version = version
        self.variables = variables
    }
}

public enum PromptVariable: Sendable, Equatable {
    case string(String)
    case inputText(String)
    case inputImage(ModelInputImage)
    case inputFile(ModelInputFile)
}

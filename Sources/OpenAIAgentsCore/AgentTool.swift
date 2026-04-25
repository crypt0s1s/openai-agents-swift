public enum AgentTool<Context: Sendable>: Sendable {
    case function(FunctionTool<Context>)
    case fileSearch(FileSearchTool)
}

public struct FileSearchTool: Sendable, Equatable {
    public let vectorStoreIDs: [String]
    public let maxNumResults: Int?
    public let includeSearchResults: Bool

    public init(
        vectorStoreIDs: [String],
        maxNumResults: Int? = nil,
        includeSearchResults: Bool = false
    ) {
        self.vectorStoreIDs = vectorStoreIDs
        self.maxNumResults = maxNumResults
        self.includeSearchResults = includeSearchResults
    }
}

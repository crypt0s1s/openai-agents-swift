public enum AgentTool<Context: Sendable>: Sendable {
    case function(FunctionTool<Context>)
    case fileSearch(FileSearchTool)
    case webSearch(WebSearchTool)
    case codeInterpreter(CodeInterpreterTool)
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

public struct WebSearchTool: Sendable, Equatable {
    public let searchContextSize: WebSearchContextSize
    public let userLocation: WebSearchUserLocation?
    public let filters: WebSearchFilters?
    public let externalWebAccess: Bool?
    public let includeSources: Bool

    public init(
        searchContextSize: WebSearchContextSize = .medium,
        userLocation: WebSearchUserLocation? = nil,
        filters: WebSearchFilters? = nil,
        externalWebAccess: Bool? = nil,
        includeSources: Bool = false
    ) {
        self.searchContextSize = searchContextSize
        self.userLocation = userLocation
        self.filters = filters
        self.externalWebAccess = externalWebAccess
        self.includeSources = includeSources
    }
}

public enum WebSearchContextSize: String, Sendable, Equatable {
    case low
    case medium
    case high
}

public struct WebSearchUserLocation: Sendable, Equatable {
    public let country: String?
    public let city: String?
    public let region: String?
    public let timezone: String?

    public init(
        country: String? = nil,
        city: String? = nil,
        region: String? = nil,
        timezone: String? = nil
    ) {
        self.country = country
        self.city = city
        self.region = region
        self.timezone = timezone
    }
}

public struct WebSearchFilters: Sendable, Equatable {
    /// Domains the hosted web search tool may search. Domain count and format are provider-enforced.
    public let allowedDomains: [String]

    public init(allowedDomains: [String]) {
        self.allowedDomains = allowedDomains
    }
}

public struct CodeInterpreterTool: Sendable, Equatable {
    public let container: CodeInterpreterContainer

    public init(container: CodeInterpreterContainer = .auto()) {
        self.container = container
    }
}

public enum CodeInterpreterContainer: Sendable, Equatable {
    case auto(fileIDs: [String] = [], memoryLimit: CodeInterpreterMemoryLimit? = nil)
    case id(String)
}

public struct CodeInterpreterMemoryLimit: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.rawValue = value
    }

    public static let oneGB: Self = "1g"
    public static let fourGB: Self = "4g"
    public static let sixteenGB: Self = "16g"
    public static let sixtyFourGB: Self = "64g"
}

public enum AgentTool<Context: Sendable>: Sendable {
    case function(FunctionTool<Context>)
    case fileSearch(FileSearchTool)
    case webSearch(WebSearchTool)
    case codeInterpreter(CodeInterpreterTool)
    case imageGeneration(ImageGenerationTool)
    case mcp(MCPTool)
}

public enum MCPToolEndpoint: Sendable, Equatable {
    case serverURL(String)
    case connectorID(String)
}

public struct MCPTool: Sendable, Equatable {
    public let serverLabel: String
    public let endpoint: MCPToolEndpoint?
    public let authorization: String?
    public let headers: [String: String]?
    public let allowedTools: MCPAllowedTools?
    public let requireApproval: MCPRequireApproval?
    public let serverDescription: String?

    public init(
        serverLabel: String,
        endpoint: MCPToolEndpoint? = nil,
        authorization: String? = nil,
        headers: [String: String]? = nil,
        allowedTools: MCPAllowedTools? = nil,
        requireApproval: MCPRequireApproval? = .never,
        serverDescription: String? = nil
    ) {
        self.serverLabel = serverLabel
        self.endpoint = endpoint
        self.authorization = authorization
        self.headers = headers
        self.allowedTools = allowedTools
        self.requireApproval = requireApproval
        self.serverDescription = serverDescription
    }
}

public enum MCPAllowedTools: Sendable, Equatable {
    case names([String])
}

public enum MCPRequireApproval: Sendable, Equatable {
    case never
    case always
    case filter(always: [String] = [], never: [String] = [])
}

public struct FileSearchTool: Sendable, Equatable {
    public let vectorStoreIDs: [String]
    public let filters: FileSearchFilter?
    public let maxNumResults: Int?
    public let rankingOptions: FileSearchRankingOptions?
    public let includeSearchResults: Bool

    public init(
        vectorStoreIDs: [String],
        filters: FileSearchFilter? = nil,
        maxNumResults: Int? = nil,
        rankingOptions: FileSearchRankingOptions? = nil,
        includeSearchResults: Bool = false
    ) {
        self.vectorStoreIDs = vectorStoreIDs
        self.filters = filters
        self.maxNumResults = maxNumResults
        self.rankingOptions = rankingOptions
        self.includeSearchResults = includeSearchResults
    }
}

public enum FileSearchFilter: Sendable, Equatable {
    case comparison(FileSearchComparisonFilter)
    case compound(FileSearchCompoundFilter)
}

public struct FileSearchComparisonFilter: Sendable, Equatable {
    public let type: FileSearchComparisonFilterType
    public let key: String
    public let value: JSONValue

    public init(type: FileSearchComparisonFilterType, key: String, value: JSONValue) {
        self.type = type
        self.key = key
        self.value = value
    }
}

public struct FileSearchCompoundFilter: Sendable, Equatable {
    public let type: FileSearchCompoundFilterType
    public let filters: [FileSearchFilter]

    public init(type: FileSearchCompoundFilterType, filters: [FileSearchFilter]) {
        self.type = type
        self.filters = filters
    }
}

public struct FileSearchComparisonFilterType: RawRepresentable, Codable, Sendable, Equatable, Hashable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public static let eq = Self(rawValue: "eq")
    public static let ne = Self(rawValue: "ne")
    public static let gt = Self(rawValue: "gt")
    public static let gte = Self(rawValue: "gte")
    public static let lt = Self(rawValue: "lt")
    public static let lte = Self(rawValue: "lte")
    public static let `in` = Self(rawValue: "in")
    public static let nin = Self(rawValue: "nin")
}

public struct FileSearchCompoundFilterType: RawRepresentable, Codable, Sendable, Equatable, Hashable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public static let and = Self(rawValue: "and")
    public static let or = Self(rawValue: "or")
}

public struct FileSearchRankingOptions: Sendable, Equatable {
    public let ranker: FileSearchRanker?
    public let scoreThreshold: Double?
    public let hybridSearch: FileSearchHybridSearch?

    public init(
        ranker: FileSearchRanker? = nil,
        scoreThreshold: Double? = nil,
        hybridSearch: FileSearchHybridSearch? = nil
    ) {
        self.ranker = ranker
        self.scoreThreshold = scoreThreshold
        self.hybridSearch = hybridSearch
    }
}

public struct FileSearchHybridSearch: Sendable, Equatable {
    public let embeddingWeight: Double
    public let textWeight: Double

    public init(embeddingWeight: Double, textWeight: Double) {
        self.embeddingWeight = embeddingWeight
        self.textWeight = textWeight
    }
}

public struct FileSearchRanker: RawRepresentable, Codable, Sendable, Equatable, Hashable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public static let auto = Self(rawValue: "auto")
    public static let default2024_11_15 = Self(rawValue: "default-2024-11-15")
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

public struct ImageGenerationTool: Sendable, Equatable {
    public let model: String?
    public let action: ImageGenerationAction?
    public let size: ImageGenerationSize?
    public let quality: ImageGenerationQuality?
    public let inputFidelity: ImageGenerationInputFidelity?
    public let inputImageMask: ImageGenerationInputImageMask?
    public let outputFormat: ImageGenerationOutputFormat?
    public let background: ImageGenerationBackground?
    public let moderation: ImageGenerationModeration?
    public let outputCompression: Int?
    public let partialImages: Int?

    public init(
        model: String? = nil,
        action: ImageGenerationAction? = nil,
        size: ImageGenerationSize? = nil,
        quality: ImageGenerationQuality? = nil,
        inputFidelity: ImageGenerationInputFidelity? = nil,
        inputImageMask: ImageGenerationInputImageMask? = nil,
        outputFormat: ImageGenerationOutputFormat? = nil,
        background: ImageGenerationBackground? = nil,
        moderation: ImageGenerationModeration? = nil,
        outputCompression: Int? = nil,
        partialImages: Int? = nil
    ) {
        self.model = model
        self.action = action
        self.size = size
        self.quality = quality
        self.inputFidelity = inputFidelity
        self.inputImageMask = inputImageMask
        self.outputFormat = outputFormat
        self.background = background
        self.moderation = moderation
        self.outputCompression = outputCompression
        self.partialImages = partialImages
    }
}

public struct ImageGenerationAction: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public static let generate: Self = "generate"
    public static let edit: Self = "edit"
    public static let auto: Self = "auto"
}

public struct ImageGenerationSize: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public static let auto: Self = "auto"
    public static let square: Self = "1024x1024"
    public static let portrait: Self = "1024x1536"
    public static let landscape: Self = "1536x1024"
}

public struct ImageGenerationQuality: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public static let auto: Self = "auto"
    public static let low: Self = "low"
    public static let medium: Self = "medium"
    public static let high: Self = "high"
}

public struct ImageGenerationInputFidelity: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public static let high: Self = "high"
    public static let low: Self = "low"
}

public struct ImageGenerationInputImageMask: Sendable, Equatable {
    public let fileID: String?
    public let imageURL: String?

    public init(fileID: String? = nil, imageURL: String? = nil) {
        self.fileID = fileID
        self.imageURL = imageURL
    }
}

public struct ImageGenerationOutputFormat: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public static let png: Self = "png"
    public static let jpeg: Self = "jpeg"
    public static let webp: Self = "webp"
}

public struct ImageGenerationBackground: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public static let auto: Self = "auto"
    public static let transparent: Self = "transparent"
    public static let opaque: Self = "opaque"
}

public struct ImageGenerationModeration: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public static let auto: Self = "auto"
    public static let low: Self = "low"
}

public struct ModelSettings: Sendable, Equatable {
    public var temperature: Double?
    public var topP: Double?
    public var maxTokens: Int?
    public var parallelToolCalls: Bool?
    public var toolChoice: ModelToolChoice?
    public var store: Bool?
    public var truncation: ModelTruncation?
    public var reasoning: ModelReasoning?
    public var verbosity: ModelTextVerbosity?
    public var metadata: [String: String]?
    public var maxToolCalls: Int?

    public init(
        temperature: Double? = nil,
        topP: Double? = nil,
        maxTokens: Int? = nil,
        parallelToolCalls: Bool? = nil,
        toolChoice: ModelToolChoice? = nil,
        store: Bool? = nil,
        truncation: ModelTruncation? = nil,
        reasoning: ModelReasoning? = nil,
        verbosity: ModelTextVerbosity? = nil,
        metadata: [String: String]? = nil,
        maxToolCalls: Int? = nil
    ) {
        self.temperature = temperature
        self.topP = topP
        self.maxTokens = maxTokens
        self.parallelToolCalls = parallelToolCalls
        self.toolChoice = toolChoice
        self.store = store
        self.truncation = truncation
        self.reasoning = reasoning
        self.verbosity = verbosity
        self.metadata = metadata
        self.maxToolCalls = maxToolCalls
    }

    public func resolved(overriding override: ModelSettings?) -> ModelSettings {
        guard let override else {
            return self
        }

        return ModelSettings(
            temperature: override.temperature ?? temperature,
            topP: override.topP ?? topP,
            maxTokens: override.maxTokens ?? maxTokens,
            parallelToolCalls: override.parallelToolCalls ?? parallelToolCalls,
            toolChoice: override.toolChoice ?? toolChoice,
            store: override.store ?? store,
            truncation: override.truncation ?? truncation,
            reasoning: override.reasoning ?? reasoning,
            verbosity: override.verbosity ?? verbosity,
            metadata: override.metadata ?? metadata,
            maxToolCalls: override.maxToolCalls ?? maxToolCalls
        )
    }
}

public struct ModelTruncation: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        rawValue = value
    }

    public static let auto: Self = "auto"
    public static let disabled: Self = "disabled"
}

public struct ModelReasoningEffort: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        rawValue = value
    }

    public static let none: Self = "none"
    public static let minimal: Self = "minimal"
    public static let low: Self = "low"
    public static let medium: Self = "medium"
    public static let high: Self = "high"
    public static let xhigh: Self = "xhigh"
}

public struct ModelReasoningSummary: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        rawValue = value
    }

    public static let auto: Self = "auto"
    public static let concise: Self = "concise"
    public static let detailed: Self = "detailed"
}

public struct ModelReasoning: Sendable, Equatable, Hashable {
    public var effort: ModelReasoningEffort?
    public var summary: ModelReasoningSummary?

    public init(effort: ModelReasoningEffort? = nil, summary: ModelReasoningSummary? = nil) {
        self.effort = effort
        self.summary = summary
    }
}

public struct ModelTextVerbosity: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        rawValue = value
    }

    public static let low: Self = "low"
    public static let medium: Self = "medium"
    public static let high: Self = "high"
}

public struct HostedToolChoice: RawRepresentable, ExpressibleByStringLiteral, Sendable, Equatable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        rawValue = value
    }

    public static let fileSearch: Self = "file_search"
    public static let webSearch: Self = "web_search"
    public static let codeInterpreter: Self = "code_interpreter"
    public static let imageGeneration: Self = "image_generation"
}

public enum ModelToolChoice: Sendable, Equatable {
    case auto
    case none
    case required
    case function(name: String)
    case hosted(HostedToolChoice)
    case mcp(serverLabel: String, name: String? = nil)
}

public struct ModelSettings: Sendable, Equatable {
    public var temperature: Double?
    public var topP: Double?
    public var maxTokens: Int?
    public var parallelToolCalls: Bool?
    public var toolChoice: ModelToolChoice?
    public var store: Bool?

    public init(
        temperature: Double? = nil,
        topP: Double? = nil,
        maxTokens: Int? = nil,
        parallelToolCalls: Bool? = nil,
        toolChoice: ModelToolChoice? = nil,
        store: Bool? = nil
    ) {
        self.temperature = temperature
        self.topP = topP
        self.maxTokens = maxTokens
        self.parallelToolCalls = parallelToolCalls
        self.toolChoice = toolChoice
        self.store = store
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
            store: override.store ?? store
        )
    }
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

public struct RequestUsage: Sendable, Equatable {
    public var inputTokens: Int
    public var outputTokens: Int
    public var totalTokens: Int
    public var inputTokensDetails: [String: Int]
    public var outputTokensDetails: [String: Int]
    public var endpoint: String?

    public init(
        inputTokens: Int = 0,
        outputTokens: Int = 0,
        totalTokens: Int = 0,
        inputTokensDetails: [String: Int] = [:],
        outputTokensDetails: [String: Int] = [:],
        endpoint: String? = nil
    ) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.totalTokens = totalTokens
        self.inputTokensDetails = inputTokensDetails
        self.outputTokensDetails = outputTokensDetails
        self.endpoint = endpoint
    }
}

public struct Usage: Sendable, Equatable {
    public var requests: Int
    public var inputTokens: Int
    public var outputTokens: Int
    public var totalTokens: Int
    public var inputTokensDetails: [[String: Int]]
    public var outputTokensDetails: [[String: Int]]
    public var requestUsageEntries: [RequestUsage]

    public init(
        requests: Int = 0,
        inputTokens: Int = 0,
        outputTokens: Int = 0,
        totalTokens: Int = 0,
        inputTokensDetails: [[String: Int]] = [],
        outputTokensDetails: [[String: Int]] = [],
        requestUsageEntries: [RequestUsage] = []
    ) {
        self.requests = requests
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.totalTokens = totalTokens
        self.inputTokensDetails = inputTokensDetails
        self.outputTokensDetails = outputTokensDetails
        self.requestUsageEntries = requestUsageEntries
    }

    public mutating func add(_ other: Usage) {
        requests += other.requests
        inputTokens += other.inputTokens
        outputTokens += other.outputTokens
        totalTokens += other.totalTokens
        inputTokensDetails.append(contentsOf: other.inputTokensDetails)
        outputTokensDetails.append(contentsOf: other.outputTokensDetails)

        if !other.requestUsageEntries.isEmpty {
            requestUsageEntries.append(contentsOf: other.requestUsageEntries)
        } else if other.requests == 1, other.totalTokens > 0 {
            requestUsageEntries.append(RequestUsage(
                inputTokens: other.inputTokens,
                outputTokens: other.outputTokens,
                totalTokens: other.totalTokens,
                inputTokensDetails: other.inputTokensDetails.first ?? [:],
                outputTokensDetails: other.outputTokensDetails.first ?? [:]
            ))
        }
    }
}

import Foundation

public struct Trace: Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    public var error: SpanError?
    public let startedAt: Date
    public var endedAt: Date?

    public init(
        id: String = UUID().uuidString,
        name: String,
        error: SpanError? = nil,
        startedAt: Date = Date(),
        endedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.error = error
        self.startedAt = startedAt
        self.endedAt = endedAt
    }
}

public struct Span: Sendable, Equatable, Identifiable {
    public let id: String
    public let traceID: String
    public let parentID: String?
    public var data: SpanData
    public var error: SpanError?
    public let startedAt: Date
    public var endedAt: Date?

    public init(
        id: String = UUID().uuidString,
        traceID: String,
        parentID: String? = nil,
        data: SpanData,
        error: SpanError? = nil,
        startedAt: Date = Date(),
        endedAt: Date? = nil
    ) {
        self.id = id
        self.traceID = traceID
        self.parentID = parentID
        self.data = data
        self.error = error
        self.startedAt = startedAt
        self.endedAt = endedAt
    }
}

public struct SpanError: Sendable, Equatable {
    public let message: String
    public let type: String

    public init(message: String, type: String) {
        self.message = message
        self.type = type
    }

    public init(_ error: any Error) {
        message = String(describing: error)
        type = String(reflecting: Swift.type(of: error))
    }
}

public enum SpanData: Sendable, Equatable {
    case task(TaskSpanData)
    case turn(TurnSpanData)
    case response(ResponseSpanData)
    case agent(AgentSpanData)
    case function(FunctionSpanData)
    case handoff(HandoffSpanData)
    case guardrail(GuardrailSpanData)

    public var usage: Usage? {
        get {
            switch self {
            case .task(let data):
                data.usage
            case .turn(let data):
                data.usage
            case .response(let data):
                data.usage
            case .agent, .function, .handoff, .guardrail:
                nil
            }
        }
        set {
            switch self {
            case .task(var data):
                data.usage = newValue
                self = .task(data)
            case .turn(var data):
                data.usage = newValue
                self = .turn(data)
            case .response(var data):
                data.usage = newValue
                self = .response(data)
            case .agent, .function, .handoff, .guardrail:
                break
            }
        }
    }
}

public struct TaskSpanData: Sendable, Equatable {
    public var name: String
    public var usage: Usage?
    public var input: String?
    public var finalOutput: String?

    public init(name: String = "run", usage: Usage? = nil, input: String? = nil, finalOutput: String? = nil) {
        self.name = name
        self.usage = usage
        self.input = input
        self.finalOutput = finalOutput
    }
}

public struct TurnSpanData: Sendable, Equatable {
    public var index: Int
    public var agentName: String
    public var usage: Usage?
    public var input: String?

    public init(index: Int, agentName: String, usage: Usage? = nil, input: String? = nil) {
        self.index = index
        self.agentName = agentName
        self.usage = usage
        self.input = input
    }
}

public struct ResponseSpanData: Sendable, Equatable {
    public var responseID: String?
    public var usage: Usage?
    public var outputText: String?

    public init(responseID: String? = nil, usage: Usage? = nil, outputText: String? = nil) {
        self.responseID = responseID
        self.usage = usage
        self.outputText = outputText
    }
}

public struct AgentSpanData: Sendable, Equatable {
    public var name: String
    public var tools: [String]?
    public var handoffs: [String]?
    public var outputType: String?

    public init(name: String, tools: [String]? = nil, handoffs: [String]? = nil, outputType: String? = nil) {
        self.name = name
        self.tools = tools
        self.handoffs = handoffs
        self.outputType = outputType
    }
}

public struct FunctionSpanData: Sendable, Equatable {
    public var name: String
    public var arguments: String?
    public var output: String?

    public init(name: String, arguments: String? = nil, output: String? = nil) {
        self.name = name
        self.arguments = arguments
        self.output = output
    }
}

public struct HandoffSpanData: Sendable, Equatable {
    public var fromAgent: String
    public var toAgent: String?

    public init(fromAgent: String, toAgent: String? = nil) {
        self.fromAgent = fromAgent
        self.toAgent = toAgent
    }
}

public struct GuardrailSpanData: Sendable, Equatable {
    public var name: String
    public var kind: GuardrailKind
    public var triggered: Bool

    public init(name: String, kind: GuardrailKind, triggered: Bool = false) {
        self.name = name
        self.kind = kind
        self.triggered = triggered
    }
}

public protocol TraceProcessor: Sendable {
    func onTraceStart(_ trace: Trace) async throws
    func onTraceEnd(_ trace: Trace) async throws
    func onSpanStart(_ span: Span) async throws
    func onSpanEnd(_ span: Span) async throws
}

public extension TraceProcessor {
    func onTraceStart(_ trace: Trace) async throws {}
    func onTraceEnd(_ trace: Trace) async throws {}
    func onSpanStart(_ span: Span) async throws {}
    func onSpanEnd(_ span: Span) async throws {}
}

public struct TracingConfiguration: Sendable {
    public var isEnabled: Bool
    public var includeSensitiveData: Bool
    public var processors: [any TraceProcessor]

    public init(
        isEnabled: Bool = false,
        includeSensitiveData: Bool = false,
        processors: [any TraceProcessor] = []
    ) {
        self.isEnabled = isEnabled
        self.includeSensitiveData = includeSensitiveData
        self.processors = processors
    }

    public static let disabled = TracingConfiguration()
}

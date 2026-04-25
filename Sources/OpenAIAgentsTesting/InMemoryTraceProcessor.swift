import OpenAIAgentsCore

public actor InMemoryTraceProcessor: TraceProcessor {
    public enum Event: Sendable, Equatable {
        case traceStart(Trace)
        case traceEnd(Trace)
        case spanStart(Span)
        case spanEnd(Span)
    }

    public private(set) var events: [Event] = []

    public init() {}

    public func onTraceStart(_ trace: Trace) async throws {
        events.append(.traceStart(trace))
    }

    public func onTraceEnd(_ trace: Trace) async throws {
        events.append(.traceEnd(trace))
    }

    public func onSpanStart(_ span: Span) async throws {
        events.append(.spanStart(span))
    }

    public func onSpanEnd(_ span: Span) async throws {
        events.append(.spanEnd(span))
    }
}

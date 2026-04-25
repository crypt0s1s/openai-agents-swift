public enum RunStreamEvent<Context: Sendable, Output: Sendable>: Sendable {
    case rawModelStreamEvent(ModelStreamEvent)
    case runItemStreamEvent(RunItemStreamEvent)
    case agentUpdatedStreamEvent(Agent<Context, Output>)
}

public enum RunItemStreamEventName: Sendable, Equatable {
    case messageOutputCreated
    case toolCalled
    case toolOutput
    case handoffRequested
    case handoffOccurred
}

public struct RunItemStreamEvent: Sendable, Equatable {
    public let name: RunItemStreamEventName
    public let item: RunItem

    public init(name: RunItemStreamEventName, item: RunItem) {
        self.name = name
        self.item = item
    }
}

public struct RunResultStream<Context: Sendable, Output: Sendable>: AsyncSequence, Sendable {
    public typealias Element = RunStreamEvent<Context, Output>

    private let stream: AsyncThrowingStream<Element, Error>
    private let state: RunResultStreamState<Context, Output>

    init(
        stream: AsyncThrowingStream<Element, Error>,
        state: RunResultStreamState<Context, Output>
    ) {
        self.stream = stream
        self.state = state
    }

    public func makeAsyncIterator() -> AsyncThrowingStream<Element, Error>.Iterator {
        stream.makeAsyncIterator()
    }

    public var currentAgent: Agent<Context, Output> {
        get async {
            await state.currentAgent
        }
    }

    public var isComplete: Bool {
        get async {
            await state.isComplete
        }
    }

    public var finalResult: RunResult<Context, Output>? {
        get async {
            await state.finalResult
        }
    }
}

actor RunResultStreamState<Context: Sendable, Output: Sendable> {
    private(set) var currentAgent: Agent<Context, Output>
    private(set) var isComplete = false
    private(set) var finalResult: RunResult<Context, Output>?

    init(currentAgent: Agent<Context, Output>) {
        self.currentAgent = currentAgent
    }

    func setCurrentAgent(_ agent: Agent<Context, Output>) {
        currentAgent = agent
    }

    func complete(with result: RunResult<Context, Output>) {
        finalResult = result
        currentAgent = result.lastAgent
        isComplete = true
    }
}

public enum RunStreamEvent<Context: Sendable, Output: Sendable>: Sendable {
    case rawModelStreamEvent(ModelStreamEvent)
    case runItemStreamEvent(RunItemStreamEvent)
    case agentUpdatedStreamEvent(Agent<Context, Output>)
}

public enum RunItemStreamEventName: Sendable, Equatable {
    case messageOutputCreated
    case toolCalled
    case toolOutput
    case mcpApprovalRequested
    case mcpListTools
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
    private let session: (any Session)?
    private let currentInputItemsForSession: [ModelInputItem]

    init(
        stream: AsyncThrowingStream<Element, Error>,
        state: RunResultStreamState<Context, Output>,
        session: (any Session)? = nil,
        currentInputItemsForSession: [ModelInputItem] = []
    ) {
        self.stream = stream
        self.state = state
        self.session = session
        self.currentInputItemsForSession = currentInputItemsForSession
    }

    public func makeAsyncIterator() -> Iterator {
        Iterator(
            iterator: stream.makeAsyncIterator(),
            state: state,
            session: session,
            currentInputItemsForSession: currentInputItemsForSession
        )
    }

    public struct Iterator: AsyncIteratorProtocol {
        private var iterator: AsyncThrowingStream<Element, Error>.Iterator
        private let state: RunResultStreamState<Context, Output>
        private let session: (any Session)?
        private let currentInputItemsForSession: [ModelInputItem]

        init(
            iterator: AsyncThrowingStream<Element, Error>.Iterator,
            state: RunResultStreamState<Context, Output>,
            session: (any Session)?,
            currentInputItemsForSession: [ModelInputItem]
        ) {
            self.iterator = iterator
            self.state = state
            self.session = session
            self.currentInputItemsForSession = currentInputItemsForSession
        }

        public mutating func next() async throws -> Element? {
            if let event = try await iterator.next() {
                return event
            }
            if let session {
                try await state.persistSessionIfNeeded(
                    session: session,
                    currentInputItems: currentInputItemsForSession
                )
            }
            return nil
        }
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
    private var didPersistSession = false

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

    func persistSessionIfNeeded(session: any Session, currentInputItems: [ModelInputItem]) async throws {
        guard !didPersistSession, let finalResult else {
            return
        }
        didPersistSession = true
        try await session.addItems(currentInputItems + finalResult.output)
    }
}

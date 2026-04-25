import OpenAIAgentsCore

public actor FakeModel: Model {
    public private(set) var requests: [ModelRequest] = []
    private var responses: [ModelResponse]
    private var streamResponses: [[ModelStreamEvent]]
    public private(set) var responseCount = 0
    public private(set) var streamResponseCount = 0

    public init(responses: [ModelResponse] = []) {
        self.responses = responses
        streamResponses = []
    }

    public func enqueueResponse(_ response: ModelResponse) {
        responses.append(response)
    }

    public func enqueueStreamResponse(_ events: [ModelStreamEvent]) {
        streamResponses.append(events)
    }

    public func getResponse(_ request: ModelRequest) async throws -> ModelResponse {
        requests.append(request)
        responseCount += 1
        guard !responses.isEmpty else {
            return ModelResponse(responseID: nil, outputText: nil)
        }

        return responses.removeFirst()
    }

    public nonisolated func streamResponse(_ request: ModelRequest) -> AsyncThrowingStream<ModelStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let events = await nextStreamResponse(for: request)
                    for event in events {
                        continuation.yield(event)
                    }
                    continuation.finish()
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func nextStreamResponse(for request: ModelRequest) -> [ModelStreamEvent] {
        requests.append(request)
        streamResponseCount += 1

        if !streamResponses.isEmpty {
            return streamResponses.removeFirst()
        }

        guard !responses.isEmpty else {
            return [.completed(ModelResponse(responseID: nil, outputText: nil))]
        }

        return [.completed(responses.removeFirst())]
    }
}

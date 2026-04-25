import OpenAIAgentsCore

public actor FakeModel: Model {
    public private(set) var requests: [ModelRequest] = []
    private var responses: [ModelResponse]
    public private(set) var responseCount = 0

    public init(responses: [ModelResponse] = []) {
        self.responses = responses
    }

    public func enqueueResponse(_ response: ModelResponse) {
        responses.append(response)
    }

    public func getResponse(_ request: ModelRequest) async throws -> ModelResponse {
        requests.append(request)
        responseCount += 1
        guard !responses.isEmpty else {
            return ModelResponse(responseID: nil, outputText: nil)
        }

        return responses.removeFirst()
    }
}

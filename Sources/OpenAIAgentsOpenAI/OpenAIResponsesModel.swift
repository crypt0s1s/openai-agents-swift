import OpenAI
import OpenAIAgentsCore

public struct OpenAIResponsesModel: Model {
    public let client: OpenAIClient
    public let model: String

    public init(client: OpenAIClient, model: String) {
        self.client = client
        self.model = model
    }

    public func getResponse(_ request: ModelRequest) async throws -> ModelResponse {
        let response = try await client.responses.create(OpenAIResponseCreateRequest(
            model: model,
            input: request.input,
            instructions: request.systemInstructions,
            previousResponseID: request.previousResponseID
        ))

        return ModelResponse(
            responseID: response.id,
            outputText: response.outputText
        )
    }
}

import Foundation
import OpenAI
import OpenAIAgentsCore
import OpenAIAgentsOpenAI
import OpenAITesting
import Testing

@Suite
struct OpenAIResponsesModelTests {
    @Test
    func requestMapsToResponsesCreate() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            systemInstructions: "Be brief.",
            input: "Hello",
            previousResponseID: "resp_previous"
        ))

        let request = try #require(transport.requests.first)
        #expect(request.method == "POST")
        #expect(request.url.path == "/v1/responses")

        let body = try requestObject(from: request)
        #expect(body["model"] as? String == "gpt-4.1-mini")
        #expect(body["input"] as? String == "Hello")
        #expect(body["instructions"] as? String == "Be brief.")
        #expect(body["previous_response_id"] as? String == "resp_previous")
    }

    @Test
    func topLevelOutputTextMapsToModelResponse() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(id: "resp_123", outputText: "Top level text"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: "Hello"))

        #expect(response == ModelResponse(responseID: "resp_123", outputText: "Top level text"))
    }

    @Test
    func nestedOutputTextMapsThroughOpenAIResponseOutputText() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(OpenAIHTTPResponse(
            statusCode: 200,
            headers: [:],
            body: Data("""
            {
              "id": "resp_nested",
              "output": [
                {
                  "id": "msg_1",
                  "type": "message",
                  "content": [
                    {
                      "type": "output_text",
                      "text": "Nested "
                    },
                    {
                      "type": "output_text",
                      "text": "text"
                    }
                  ]
                }
              ]
            }
            """.utf8)
        ))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: "Hello"))

        #expect(response == ModelResponse(responseID: "resp_nested", outputText: "Nested text"))
    }

    private func successResponse(id: String = "resp_123", outputText: String) -> OpenAIHTTPResponse {
        OpenAIHTTPResponse(
            statusCode: 200,
            headers: [:],
            body: Data(#"{"id":"\#(id)","status":"completed","output_text":"\#(outputText)"}"#.utf8)
        )
    }

    private func requestObject(from request: OpenAIHTTPRequest) throws -> [String: Any] {
        let body = try #require(request.body)
        return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }
}

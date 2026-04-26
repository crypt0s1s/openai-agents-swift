import Foundation
import OpenAI
import OpenAIAgentsCore
import OpenAIAgentsOpenAI
import OpenAITesting
import Testing

@Suite
struct OpenAIResponsesModelStreamingTests {
    @Test
    func streamResponseMapsRawDeltasAndCompletedModelResponse() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueStream(chunks: [
            streamChunk(#"{"type":"response.output_text.delta","delta":"Hel"}"#),
            streamChunk(#"{"type":"response.output_text.delta","delta":"lo"}"#),
            streamChunk(#"{"type":"response.completed","response":{"id":"resp_1","output_text":"Hello"}}"#),
            OpenAIStreamChunk(data: Data("[DONE]".utf8)),
        ])
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let events = try await collect(model.streamResponse(ModelRequest(input: "Hi")))

        #expect(rawTypes(in: events) == [
            "response.output_text.delta",
            "response.output_text.delta",
            "response.completed",
        ])
        #expect(textDeltas(in: events) == ["Hel", "lo"])
        #expect(completedResponses(in: events) == [
            ModelResponse(responseID: "resp_1", outputText: "Hello"),
        ])

        let request = try #require(transport.requests.first)
        let body = try #require(request.body)
        let object = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(object["stream"] as? Bool == true)
        #expect(request.headers["Accept"] == "text/event-stream")
    }

    @Test
    func streamResponseMapsCompletedResponseUsage() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueStream(chunks: [
            streamChunk(#"{"type":"response.output_text.delta","delta":"Hello"}"#),
            streamChunk(#"{"type":"response.completed","response":{"id":"resp_1","output_text":"Hello","usage":{"input_tokens":3,"output_tokens":4,"total_tokens":7}}}"#),
            OpenAIStreamChunk(data: Data("[DONE]".utf8)),
        ])
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let events = try await collect(model.streamResponse(ModelRequest(input: "Hi")))

        #expect(completedResponses(in: events) == [
            ModelResponse(
                responseID: "resp_1",
                outputText: "Hello",
                usage: Usage(requests: 1, inputTokens: 3, outputTokens: 4, totalTokens: 7)
            ),
        ])
    }

    @Test
    func streamResponseMissingCompletedUsageMapsToZeroUsage() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueStream(chunks: [
            streamChunk(#"{"type":"response.completed","response":{"id":"resp_1","output_text":"Hello"}}"#),
        ])
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let events = try await collect(model.streamResponse(ModelRequest(input: "Hi")))

        #expect(completedResponses(in: events).first?.usage == Usage())
    }

    @Test
    func streamResponseCompletedMCPCallMapsToHostedToolCalls() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueStream(chunks: [
            streamChunk(#"{"type":"response.completed","response":{"id":"resp_1","output":[{"id":"mcp_123","type":"mcp_call","status":"completed","server_label":"deepwiki","name":"search","arguments":"{\"query\":\"agents\"}","output":"metadata"}]}}"#),
        ])
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let events = try await collect(model.streamResponse(ModelRequest(input: "Hi")))

        #expect(completedResponses(in: events) == [
            ModelResponse(
                responseID: "resp_1",
                hostedToolCalls: [
                    HostedToolCall(
                        id: "mcp_123",
                        type: "mcp_call",
                        status: "completed",
                        serverLabel: "deepwiki",
                        name: "search",
                        arguments: #"{"query":"agents"}"#,
                        output: "metadata"
                    ),
                ]
            ),
        ])
    }

    @Test
    func streamResponseAccumulatesFunctionCallArguments() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueStream(chunks: [
            streamChunk(#"{"type":"response.output_item.added","output_index":0,"item":{"id":"fc_1","type":"function_call","call_id":"call_1","name":"get_weather","arguments":"","status":"in_progress"}}"#),
            streamChunk(#"{"type":"response.function_call_arguments.delta","output_index":0,"delta":"{\"city\""}"#),
            streamChunk(#"{"type":"response.function_call_arguments.delta","output_index":0,"delta":":\"Sydney\"}"}"#),
            streamChunk(#"{"type":"response.function_call_arguments.done","output_index":0,"arguments":"{\"city\":\"Sydney\"}"}"#),
            streamChunk(#"{"type":"response.completed","response":{"id":"resp_1","output":[{"type":"function_call","call_id":"call_1","name":"get_weather","arguments":"{\"city\":\"Sydney\"}"}]}}"#),
        ])
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let events = try await collect(model.streamResponse(ModelRequest(input: "Weather?")))

        #expect(completedResponses(in: events) == [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [
                    FunctionCall(callID: "call_1", name: "get_weather", arguments: #"{"city":"Sydney"}"#),
                ]
            ),
        ])
    }

    @Test
    func streamResponseThrowsIfStreamClosesWithoutCompletedEvent() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueStream(chunks: [
            streamChunk(#"{"type":"response.output_text.delta","delta":"partial"}"#),
            OpenAIStreamChunk(data: Data("[DONE]".utf8)),
        ])
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        var receivedDeltas: [String] = []
        do {
            for try await event in model.streamResponse(ModelRequest(input: "Hi")) {
                if case let .textDelta(delta) = event {
                    receivedDeltas.append(delta)
                }
            }
            Issue.record("Expected missing final output")
        } catch let error as AgentError {
            #expect(error == .missingFinalOutput)
            #expect(receivedDeltas == ["partial"])
        }
    }

    private func collect(_ stream: AsyncThrowingStream<ModelStreamEvent, Error>) async throws -> [ModelStreamEvent] {
        var events: [ModelStreamEvent] = []
        for try await event in stream {
            events.append(event)
        }
        return events
    }

    private func rawTypes(in events: [ModelStreamEvent]) -> [String] {
        events.compactMap { event in
            guard case let .raw(type, _) = event else {
                return nil
            }
            return type
        }
    }

    private func textDeltas(in events: [ModelStreamEvent]) -> [String] {
        events.compactMap { event in
            guard case let .textDelta(delta) = event else {
                return nil
            }
            return delta
        }
    }

    private func completedResponses(in events: [ModelStreamEvent]) -> [ModelResponse] {
        events.compactMap { event in
            guard case let .completed(response) = event else {
                return nil
            }
            return response
        }
    }

    private func streamChunk(_ json: String) -> OpenAIStreamChunk {
        OpenAIStreamChunk(data: Data(json.utf8))
    }
}

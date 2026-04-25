import OpenAIAgentsCore
import OpenAIAgentsTesting
import Testing

@Suite
struct RunnerTests {
    @Test
    func textInputReturnsFinalOutputAndCapturesRawResponse() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Hello there"),
        ])
        let agent = TextAgent<Void>(name: "test", instructions: "Be brief.", model: model)
        let runner = Runner()

        let result = try await runner.run(agent, input: "Hello", context: ())

        #expect(result.input == "Hello")
        #expect(result.finalOutput == "Hello there")
        #expect(result.rawResponses == [ModelResponse(responseID: "resp_123", outputText: "Hello there")])
        #expect(result.newItems == [
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "test"),
                text: "Hello there",
                responseID: "resp_123"
            )),
        ])
        #expect(result.lastResponseID == "resp_123")
        #expect(result.lastAgent.name == "test")
        let requests = await model.requests
        #expect(requests == [
            ModelRequest(systemInstructions: "Be brief.", input: .text("Hello"), previousResponseID: nil),
        ])
        #expect(requests.first?.outputFormat == nil)
    }

    @Test
    func runnerSendsEnabledToolDefinitionsToModel() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [weatherTool()]
        )
        let runner = Runner()

        _ = try await runner.run(agent, input: "Weather?", context: ())

        let requests = await model.requests
        #expect(requests.first?.tools == [
            .function(
                name: "get_weather",
                description: "Gets weather.",
                parameters: objectSchema,
                strict: true
            ),
        ])
    }

    @Test
    func runnerInvokesOneToolThenReturnsFinalText() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: #"{"city":"Sydney"}"#)]
            ),
            ModelResponse(responseID: "resp_2", outputText: "It is sunny."),
        ])
        let agent = TextAgent<Void>(name: "test", model: model, tools: [weatherTool(output: "sunny")])
        let runner = Runner()

        let result = try await runner.run(agent, input: "Weather?", context: ())

        #expect(result.finalOutput == "It is sunny.")
        #expect(result.rawResponses.count == 2)
        #expect(result.newItems == [
            .toolCall(ToolCallItem(
                agent: RunItemAgent(name: "test"),
                callID: "call_1",
                name: "get_weather",
                arguments: #"{"city":"Sydney"}"#,
                responseID: "resp_1"
            )),
            .toolCallOutput(ToolCallOutputItem(
                agent: RunItemAgent(name: "test"),
                callID: "call_1",
                output: "sunny"
            )),
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "test"),
                text: "It is sunny.",
                responseID: "resp_2"
            )),
        ])
        let requests = await model.requests
        #expect(requests.map(\.input) == [
            .text("Weather?"),
            .functionCallOutputs([FunctionCallOutput(callID: "call_1", output: "sunny")]),
        ])
        #expect(requests[1].previousResponseID == "resp_1")
        #expect(requests[1].tools.count == 1)
    }

    @Test
    func structuredAgentSendsOutputFormatAndReturnsDecodedFinalOutput() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: #"{"answer":"42"}"#),
        ])
        let agent = Agent<Void, Answer>(
            name: "test",
            model: model,
            outputSchema: answerOutputSchema
        )
        let runner = Runner()

        let result = try await runner.run(agent, input: "Answer?", context: ())

        #expect(result.finalOutput == Answer(answer: "42"))
        #expect(result.newItems == [
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "test"),
                text: #"{"answer":"42"}"#,
                responseID: "resp_123"
            )),
        ])
        let requests = await model.requests
        #expect(requests.first?.outputFormat == answerOutputFormat)
    }

    @Test
    func toolLoopRunsBeforeStructuredFinalParseAndKeepsOutputFormat() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: #"{"city":"Sydney"}"#)]
            ),
            ModelResponse(responseID: "resp_2", outputText: #"{"answer":"sunny"}"#),
        ])
        let agent = Agent<Void, Answer>(
            name: "test",
            model: model,
            tools: [weatherTool(output: "sunny")],
            outputSchema: answerOutputSchema
        )
        let runner = Runner()

        let result = try await runner.run(agent, input: "Weather?", context: ())

        #expect(result.finalOutput == Answer(answer: "sunny"))
        #expect(result.newItems.suffix(1) == [
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "test"),
                text: #"{"answer":"sunny"}"#,
                responseID: "resp_2"
            )),
        ])
        let requests = await model.requests
        #expect(requests.map(\.outputFormat) == [answerOutputFormat, answerOutputFormat])
        #expect(requests.map(\.input) == [
            .text("Weather?"),
            .functionCallOutputs([FunctionCallOutput(callID: "call_1", output: "sunny")]),
        ])
    }

    @Test
    func invalidStructuredFinalJSONThrowsInvalidFinalOutput() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: #"{"answer":}"#),
        ])
        let agent = Agent<Void, Answer>(
            name: "test",
            model: model,
            outputSchema: answerOutputSchema
        )
        let runner = Runner()

        do {
            _ = try await runner.run(agent, input: "Answer?", context: ())
            Issue.record("Expected invalidFinalOutput")
        } catch AgentError.invalidFinalOutput(let rawOutput, let message) {
            #expect(rawOutput == #"{"answer":}"#)
            #expect(!message.isEmpty)
        }
    }

    @Test
    func runnerInvokesTwoToolCallsSeriallyAndSubmitsTogether() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [
                    FunctionCall(callID: "call_1", name: "first", arguments: "{}"),
                    FunctionCall(callID: "call_2", name: "second", arguments: "{}"),
                ]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let recorder = ToolRecorder()
        let first = FunctionTool<Void>(name: "first", parameters: objectSchema) { _, _ in
            await recorder.append("first")
            return "one"
        }
        let second = FunctionTool<Void>(name: "second", parameters: objectSchema) { _, _ in
            await recorder.append("second")
            return "two"
        }
        let agent = TextAgent<Void>(name: "test", model: model, tools: [first, second])
        let runner = Runner()

        let result = try await runner.run(agent, input: "Run both", context: ())

        #expect(await recorder.values == ["first", "second"])
        #expect(result.newItems == [
            .toolCall(ToolCallItem(
                agent: RunItemAgent(name: "test"),
                callID: "call_1",
                name: "first",
                arguments: "{}",
                responseID: "resp_1"
            )),
            .toolCall(ToolCallItem(
                agent: RunItemAgent(name: "test"),
                callID: "call_2",
                name: "second",
                arguments: "{}",
                responseID: "resp_1"
            )),
            .toolCallOutput(ToolCallOutputItem(
                agent: RunItemAgent(name: "test"),
                callID: "call_1",
                output: "one"
            )),
            .toolCallOutput(ToolCallOutputItem(
                agent: RunItemAgent(name: "test"),
                callID: "call_2",
                output: "two"
            )),
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "test"),
                text: "Done",
                responseID: "resp_2"
            )),
        ])
        let requests = await model.requests
        #expect(requests[1].input == .functionCallOutputs([
            FunctionCallOutput(callID: "call_1", output: "one"),
            FunctionCallOutput(callID: "call_2", output: "two"),
        ]))
    }

    @Test
    func disabledToolIsNotAdvertisedAndReturnedCallIsUnknownTool() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "disabled", arguments: "{}")]
            ),
        ])
        let tool = FunctionTool<Void>(
            name: "disabled",
            parameters: objectSchema,
            isEnabled: false
        ) { _, _ in
            "unused"
        }
        let agent = TextAgent<Void>(name: "test", model: model, tools: [tool])
        let runner = Runner()

        await #expect(throws: AgentError.unknownTool(name: "disabled")) {
            _ = try await runner.run(agent, input: "Use tool", context: ())
        }
        let requests = await model.requests
        #expect(requests.count == 1)
        #expect(requests[0].tools.isEmpty)
    }

    @Test
    func unknownToolThrowsTypedError() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "missing", arguments: "{}")]
            ),
        ])
        let agent = TextAgent<Void>(name: "test", model: model, tools: [weatherTool()])
        let runner = Runner()

        await #expect(throws: AgentError.unknownTool(name: "missing")) {
            _ = try await runner.run(agent, input: "Use tool", context: ())
        }
    }

    @Test
    func malformedFunctionCallThrowsTypedError() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: nil, name: "get_weather", arguments: "{}")]
            ),
        ])
        let agent = TextAgent<Void>(name: "test", model: model, tools: [weatherTool()])
        let runner = Runner()

        await #expect(throws: AgentError.malformedFunctionCall) {
            _ = try await runner.run(agent, input: "Use tool", context: ())
        }
    }

    @Test
    func toolFailureThrowsTypedError() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "fail", arguments: "{}")]
            ),
        ])
        let tool = FunctionTool<Void>(name: "fail", parameters: objectSchema) { _, _ in
            throw TestToolError()
        }
        let agent = TextAgent<Void>(name: "test", model: model, tools: [tool])
        let runner = Runner()

        await #expect(throws: AgentError.toolInvocationFailed(name: "fail")) {
            _ = try await runner.run(agent, input: "Use tool", context: ())
        }
    }

    @Test
    func maxTurnsZeroThrowsBeforeModelCall() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "should not be used"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let runner = Runner()

        await #expect(throws: AgentError.maxTurnsExceeded) {
            _ = try await runner.run(agent, input: "Hello", context: (), maxTurns: 0)
        }
        let requests = await model.requests
        #expect(requests.isEmpty)
    }

    @Test(arguments: [nil, ""])
    func nilOrEmptyOutputThrowsMissingFinalOutput(outputText: String?) async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: outputText),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let runner = Runner()

        await #expect(throws: AgentError.missingFinalOutput) {
            _ = try await runner.run(agent, input: "Hello", context: ())
        }
        let requests = await model.requests
        #expect(requests.count == 1)
    }

    @Test
    func maxTurnsReachedAfterToolLoopThrows() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
        ])
        let recorder = ToolRecorder()
        let tool = FunctionTool<Void>(name: "get_weather", parameters: objectSchema) { _, _ in
            await recorder.append("invoked")
            return "weather"
        }
        let agent = TextAgent<Void>(name: "test", model: model, tools: [tool])
        let runner = Runner()

        await #expect(throws: AgentError.maxTurnsExceeded) {
            _ = try await runner.run(agent, input: "Weather?", context: (), maxTurns: 1)
        }
        let requests = await model.requests
        #expect(requests.count == 1)
        #expect(await recorder.values.isEmpty)
    }

    private var objectSchema: JSONSchema {
        [
            "type": .string("object"),
            "properties": .object([:]),
            "additionalProperties": .bool(false),
        ]
    }

    private var answerSchema: JSONSchema {
        [
            "type": .string("object"),
            "properties": .object([
                "answer": .object(["type": .string("string")]),
            ]),
            "required": .array([.string("answer")]),
            "additionalProperties": .bool(false),
        ]
    }

    private var answerOutputSchema: OutputSchema<Answer> {
        OutputSchema(
            name: "Answer",
            description: "Answer schema.",
            schema: answerSchema,
            strict: true
        )
    }

    private var answerOutputFormat: ModelOutputFormat {
        ModelOutputFormat(
            name: "Answer",
            description: "Answer schema.",
            schema: answerSchema,
            strict: true
        )
    }

    private func weatherTool(output: String = "weather") -> FunctionTool<Void> {
        FunctionTool<Void>(
            name: "get_weather",
            description: "Gets weather.",
            parameters: objectSchema
        ) { _, arguments in
            #expect(arguments == #"{"city":"Sydney"}"# || arguments == "{}")
            return output
        }
    }
}

private struct Answer: Decodable, Equatable, Sendable {
    let answer: String
}

private actor ToolRecorder {
    private(set) var values: [String] = []

    func append(_ value: String) {
        values.append(value)
    }
}

private struct TestToolError: Error {}

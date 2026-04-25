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
        #expect(result.lastResponseID == "resp_123")
        #expect(result.lastAgent.name == "test")
        let requests = await model.requests
        #expect(requests == [
            ModelRequest(systemInstructions: "Be brief.", input: .text("Hello"), previousResponseID: nil),
        ])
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
        let requests = await model.requests
        #expect(requests.map(\.input) == [
            .text("Weather?"),
            .functionCallOutputs([FunctionCallOutput(callID: "call_1", output: "sunny")]),
        ])
        #expect(requests[1].previousResponseID == "resp_1")
        #expect(requests[1].tools.count == 1)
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

        _ = try await runner.run(agent, input: "Run both", context: ())

        #expect(await recorder.values == ["first", "second"])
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

private actor ToolRecorder {
    private(set) var values: [String] = []

    func append(_ value: String) {
        values.append(value)
    }
}

private struct TestToolError: Error {}

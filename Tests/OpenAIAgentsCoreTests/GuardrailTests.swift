import OpenAIAgentsCore
import OpenAIAgentsTesting
import Testing

@Suite
struct GuardrailTests {
    @Test
    func inputGuardrailSuccessRunsBeforeModelCallAndIsRecorded() async throws {
        let events = EventLog()
        let model = RecordingModel(
            responses: [ModelResponse(responseID: "resp_1", outputText: "Done")],
            events: events
        )
        let guardrail = InputGuardrail<Void, String>(name: "input_check") { _, _, input in
            await events.append("guardrail:\(input)")
            return GuardrailFunctionOutput(outputInfo: .string("ok"), tripwireTriggered: false)
        }
        let agent = TextAgent<Void>(name: "Agent", model: model, inputGuardrails: [guardrail])
        let runner = Runner()

        let result = try await runner.run(agent, input: "Hello", context: ())

        #expect(await events.values == ["guardrail:Hello", "model"])
        #expect(result.inputGuardrailResults == [
            InputGuardrailResult(
                guardrail: GuardrailMetadata(kind: .input, name: "input_check"),
                output: GuardrailFunctionOutput(outputInfo: .string("ok"), tripwireTriggered: false)
            ),
        ])
    }

    @Test
    func inputGuardrailReceivesOnlyTextPartsFromContentMessages() async throws {
        let events = EventLog()
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Done"),
        ])
        let guardrail = InputGuardrail<Void, String>(name: "input_check") { _, _, input in
            await events.append(input)
            return GuardrailFunctionOutput(tripwireTriggered: false)
        }
        let agent = TextAgent<Void>(name: "Agent", model: model, inputGuardrails: [guardrail])

        _ = try await Runner().run(agent, input: [
            .text("First"),
            .image(ModelInputImage(imageURL: "https://example.com/image.png")),
            .file(ModelInputFile(fileID: "file_123")),
            .text("Second"),
        ], context: ())

        #expect(await events.values == ["First\nSecond"])
    }

    @Test
    func inputTripwirePreventsModelCallAndThrowsTypedError() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "should not be used"),
        ])
        let guardrail = InputGuardrail<Void, String>(name: "block") { _, _, _ in
            GuardrailFunctionOutput(outputInfo: .string("blocked"), tripwireTriggered: true)
        }
        let agent = TextAgent<Void>(name: "Agent", model: model, inputGuardrails: [guardrail])
        let runner = Runner()

        do {
            _ = try await runner.run(agent, input: "Hello", context: ())
            Issue.record("Expected InputGuardrailTripwireTriggered")
        } catch let error as InputGuardrailTripwireTriggered {
            #expect(error.result.guardrail == GuardrailMetadata(kind: .input, name: "block"))
            #expect(error.result.output == GuardrailFunctionOutput(
                outputInfo: .string("blocked"),
                tripwireTriggered: true
            ))
        }
        #expect(await model.requests.isEmpty)
    }

    @Test
    func inputGuardrailsRunOnceAcrossToolLoop() async throws {
        let events = EventLog()
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "tool", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let guardrail = InputGuardrail<Void, String>(name: "once") { _, _, _ in
            await events.append("guardrail")
            return GuardrailFunctionOutput(tripwireTriggered: false)
        }
        let tool = FunctionTool<Void>(name: "tool", parameters: objectSchema) { _, _ in
            "tool output"
        }
        let agent = TextAgent<Void>(
            name: "Agent",
            model: model,
            functionTools: [tool],
            inputGuardrails: [guardrail]
        )
        let runner = Runner()

        _ = try await runner.run(agent, input: "Use tool", context: ())

        #expect(await events.values == ["guardrail"])
        #expect(await model.requests.count == 2)
    }

    @Test
    func inputGuardrailUsesStartingAgentAfterLaterHandoff() async throws {
        let events = EventLog()
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            ),
        ])
        let targetModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_2", outputText: "Target answer"),
        ])
        let target = TextAgent<Void>(name: "Target", model: targetModel)
        let guardrail = InputGuardrail<Void, String>(name: "starting_agent") { _, agent, _ in
            await events.append(agent.name)
            return GuardrailFunctionOutput(tripwireTriggered: false)
        }
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            handoffs: [Handoff(agent: target)],
            inputGuardrails: [guardrail]
        )
        let runner = Runner()

        let result = try await runner.run(source, input: "Transfer", context: ())

        #expect(await events.values == ["Source"])
        #expect(result.lastAgent.name == "Target")
    }

    @Test
    func agentAndRunLevelInputGuardrailsRunInOrder() async throws {
        let events = EventLog()
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Done"),
        ])
        let agentGuardrail = InputGuardrail<Void, String>(name: "agent") { _, _, _ in
            await events.append("agent")
            return GuardrailFunctionOutput(tripwireTriggered: false)
        }
        let runGuardrail = InputGuardrail<Void, String>(name: "run") { _, _, _ in
            await events.append("run")
            return GuardrailFunctionOutput(tripwireTriggered: false)
        }
        let agent = TextAgent<Void>(name: "Agent", model: model, inputGuardrails: [agentGuardrail])
        let runner = Runner()

        let result = try await runner.run(
            agent,
            input: "Hello",
            context: (),
            inputGuardrails: [runGuardrail]
        )

        #expect(await events.values == ["agent", "run"])
        #expect(result.inputGuardrailResults.map(\.guardrail.name) == ["agent", "run"])
    }

    @Test
    func outputGuardrailSuccessRunsAfterFinalParsingAndIsRecorded() async throws {
        let events = EventLog()
        let model = RecordingModel(
            responses: [ModelResponse(responseID: "resp_1", outputText: #"{"answer":"42"}"#)],
            events: events
        )
        let guardrail = OutputGuardrail<Void, Answer>(name: "output_check") { _, _, output in
            await events.append("guardrail:\(output.answer)")
            return GuardrailFunctionOutput(outputInfo: .string(output.answer), tripwireTriggered: false)
        }
        let agent = Agent<Void, Answer>(
            name: "Agent",
            model: model,
            outputGuardrails: [guardrail],
            outputSchema: answerOutputSchema
        )
        let runner = Runner()

        let result = try await runner.run(agent, input: "Answer?", context: ())

        #expect(await events.values == ["model", "guardrail:42"])
        #expect(result.outputGuardrailResults.count == 1)
        #expect(result.outputGuardrailResults[0].guardrail == GuardrailMetadata(kind: .output, name: "output_check"))
        #expect(result.outputGuardrailResults[0].agent == RunItemAgent(name: "Agent"))
        #expect(result.outputGuardrailResults[0].agentOutput == Answer(answer: "42"))
        #expect(result.outputGuardrailResults[0].output == GuardrailFunctionOutput(
            outputInfo: .string("42"),
            tripwireTriggered: false
        ))
    }

    @Test
    func outputTripwireThrowsTypedError() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "unsafe"),
        ])
        let guardrail = OutputGuardrail<Void, String>(name: "block_output") { _, _, output in
            GuardrailFunctionOutput(outputInfo: .string(output), tripwireTriggered: true)
        }
        let agent = TextAgent<Void>(name: "Agent", model: model, outputGuardrails: [guardrail])
        let runner = Runner()

        do {
            _ = try await runner.run(agent, input: "Hello", context: ())
            Issue.record("Expected OutputGuardrailTripwireTriggered")
        } catch let error as OutputGuardrailTripwireTriggered<String> {
            #expect(error.result.guardrail == GuardrailMetadata(kind: .output, name: "block_output"))
            #expect(error.result.agent == RunItemAgent(name: "Agent"))
            #expect(error.result.agentOutput == "unsafe")
            #expect(error.result.output.tripwireTriggered)
        }
    }

    @Test
    func outputGuardrailUsesFinalActiveAgentAfterHandoff() async throws {
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            ),
        ])
        let targetModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_2", outputText: "Target answer"),
        ])
        let guardrail = OutputGuardrail<Void, String>(name: "final_agent") { _, agent, _ in
            #expect(agent.name == "Target")
            return GuardrailFunctionOutput(tripwireTriggered: false)
        }
        let target = TextAgent<Void>(name: "Target", model: targetModel, outputGuardrails: [guardrail])
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            handoffs: [Handoff(agent: target)]
        )
        let runner = Runner()

        let result = try await runner.run(source, input: "Transfer", context: ())

        #expect(result.outputGuardrailResults.map(\.agent.name) == ["Target"])
    }

    @Test
    func agentAndRunLevelOutputGuardrailsRunInOrder() async throws {
        let events = EventLog()
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Done"),
        ])
        let agentGuardrail = OutputGuardrail<Void, String>(name: "agent") { _, _, _ in
            await events.append("agent")
            return GuardrailFunctionOutput(tripwireTriggered: false)
        }
        let runGuardrail = OutputGuardrail<Void, String>(name: "run") { _, _, _ in
            await events.append("run")
            return GuardrailFunctionOutput(tripwireTriggered: false)
        }
        let agent = TextAgent<Void>(name: "Agent", model: model, outputGuardrails: [agentGuardrail])
        let runner = Runner()

        let result = try await runner.run(
            agent,
            input: "Hello",
            context: (),
            outputGuardrails: [runGuardrail]
        )

        #expect(await events.values == ["agent", "run"])
        #expect(result.outputGuardrailResults.map(\.guardrail.name) == ["agent", "run"])
    }

    @Test
    func guardrailExecutionFailureWrapsMetadataAndMessage() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "should not be used"),
        ])
        let guardrail = InputGuardrail<Void, String>(name: "throws") { _, _, _ in
            throw GuardrailTestError()
        }
        let agent = TextAgent<Void>(name: "Agent", model: model, inputGuardrails: [guardrail])
        let runner = Runner()

        do {
            _ = try await runner.run(agent, input: "Hello", context: ())
            Issue.record("Expected GuardrailExecutionFailed")
        } catch let error as GuardrailExecutionFailed {
            #expect(error.guardrail == GuardrailMetadata(kind: .input, name: "throws"))
            #expect(error.message.contains("GuardrailTestError"))
        }
    }
}

private let objectSchema: JSONSchema = [
    "type": .string("object"),
    "properties": .object([:]),
    "additionalProperties": .bool(false),
]

private let answerSchema: JSONSchema = [
    "type": .string("object"),
    "properties": .object([
        "answer": .object(["type": .string("string")]),
    ]),
    "required": .array([.string("answer")]),
    "additionalProperties": .bool(false),
]

private let answerOutputSchema = OutputSchema<Answer>(
    name: "Answer",
    description: "Answer schema.",
    schema: answerSchema,
    strict: true
)

private struct Answer: Decodable, Equatable, Sendable {
    let answer: String
}

private actor EventLog {
    private(set) var values: [String] = []

    func append(_ value: String) {
        values.append(value)
    }
}

private actor RecordingModel: Model {
    private var responses: [ModelResponse]
    private let events: EventLog

    init(responses: [ModelResponse], events: EventLog) {
        self.responses = responses
        self.events = events
    }

    func getResponse(_ request: ModelRequest) async throws -> ModelResponse {
        await events.append("model")
        guard !responses.isEmpty else {
            return ModelResponse(responseID: nil, outputText: nil)
        }
        return responses.removeFirst()
    }
}

private struct GuardrailTestError: Error {}

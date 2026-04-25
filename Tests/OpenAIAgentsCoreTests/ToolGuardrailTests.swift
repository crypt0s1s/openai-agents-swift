import OpenAIAgentsCore
import OpenAIAgentsTesting
import Testing

@Suite
struct ToolGuardrailTests {
    @Test
    func inputAllowInvokesToolAndRecordsResult() async throws {
        let recorder = ToolGuardrailRecorder()
        let guardrail = ToolInputGuardrail<Void>(name: "allow_input") { data in
            await recorder.append("guardrail:\(data.toolCall.arguments)")
            return .allow(outputInfo: .string("ok"))
        }
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            inputGuardrails: [guardrail]
        ) { _, _ in
            await recorder.append("invoke")
            return "tool output"
        }
        let result = try await runToolLoop(tool: tool)

        #expect(await recorder.values == ["guardrail:{}", "invoke"])
        #expect(result.toolInputGuardrailResults == [
            ToolInputGuardrailResult(
                guardrail: metadata(kind: .input, name: "allow_input"),
                output: .allow(outputInfo: .string("ok"))
            ),
        ])
        #expect(result.output.contains(.functionCallOutput(callID: "call_1", output: "tool output")))
    }

    @Test
    func inputRejectSkipsInvokeSubmitsMessageAndStopsLaterGuardrails() async throws {
        let recorder = ToolGuardrailRecorder()
        let reject = ToolInputGuardrail<Void>(name: "reject") { _ in
            await recorder.append("reject")
            return .rejectContent("blocked")
        }
        let later = ToolInputGuardrail<Void>(name: "later") { _ in
            await recorder.append("later")
            return .allow()
        }
        let model = toolLoopModel()
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            inputGuardrails: [reject, later]
        ) { _, _ in
            await recorder.append("invoke")
            return "unused"
        }
        let result = try await Runner().run(
            TextAgent<Void>(name: "test", model: model, functionTools: [tool]),
            input: "go",
            context: ()
        )

        #expect(await recorder.values == ["reject"])
        #expect(result.toolInputGuardrailResults.map(\.guardrail.name) == ["reject"])
        #expect(result.newItems.contains(.toolCallOutput(ToolCallOutputItem(
            agent: RunItemAgent(name: "test"),
            callID: "call_1",
            output: "blocked"
        ))))
        let requests = await model.requests
        #expect(requests[1].input == .functionCallOutputs([
            FunctionCallOutput(callID: "call_1", output: "blocked"),
        ]))
    }

    @Test
    func inputThrowStopsToolOutputAndLaterWork() async throws {
        let recorder = ToolGuardrailRecorder()
        let allow = ToolInputGuardrail<Void>(name: "allow") { _ in
            await recorder.append("allow")
            return .allow()
        }
        let block = ToolInputGuardrail<Void>(name: "block") { _ in
            await recorder.append("block")
            return .throwException(outputInfo: .string("no"))
        }
        let later = ToolInputGuardrail<Void>(name: "later") { _ in
            await recorder.append("later")
            return .allow()
        }
        let model = toolLoopModel()
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            inputGuardrails: [allow, block, later]
        ) { _, _ in
            await recorder.append("invoke")
            return "unused"
        }
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])

        do {
            _ = try await Runner().run(agent, input: "go", context: ())
            Issue.record("Expected tool input guardrail tripwire")
        } catch let error as ToolInputGuardrailTripwireTriggered {
            #expect(error.result.guardrail.name == "block")
            #expect(error.priorResults.map(\.guardrail.name) == ["allow"])
        }

        #expect(await recorder.values == ["allow", "block"])
    }

    @Test
    func outputAllowSubmitsOriginalOutputAndRecordsResult() async throws {
        let guardrail = ToolOutputGuardrail<Void>(name: "allow_output") { data in
            #expect(data.output == "tool output")
            return .allow(outputInfo: .string("checked"))
        }
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            outputGuardrails: [guardrail]
        ) { _, _ in
            "tool output"
        }
        let result = try await runToolLoop(tool: tool)

        #expect(result.toolOutputGuardrailResults == [
            ToolOutputGuardrailResult(
                guardrail: metadata(kind: .output, name: "allow_output"),
                output: .allow(outputInfo: .string("checked"))
            ),
        ])
        #expect(result.output.contains(.functionCallOutput(callID: "call_1", output: "tool output")))
    }

    @Test
    func outputRejectReplacesSubmittedAndPersistedOutput() async throws {
        let session = MemorySession()
        let guardrail = ToolOutputGuardrail<Void>(name: "replace") { _ in
            .rejectContent("replacement")
        }
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            outputGuardrails: [guardrail]
        ) { _, _ in
            "raw"
        }
        let result = try await runToolLoop(tool: tool, session: session)

        #expect(result.output.contains(.functionCallOutput(callID: "call_1", output: "replacement")))
        #expect(try await session.getItems(limit: nil).contains(.functionCallOutput(
            callID: "call_1",
            output: "replacement"
        )))
    }

    @Test
    func outputThrowRunsAfterInvokeButBeforeOutputAppend() async throws {
        let recorder = ToolGuardrailRecorder()
        let guardrail = ToolOutputGuardrail<Void>(name: "block_output") { _ in
            await recorder.append("guardrail")
            return .throwException()
        }
        let model = toolLoopModel()
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            outputGuardrails: [guardrail]
        ) { _, _ in
            await recorder.append("invoke")
            return "raw"
        }
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])

        do {
            _ = try await Runner().run(agent, input: "go", context: ())
            Issue.record("Expected tool output guardrail tripwire")
        } catch let error as ToolOutputGuardrailTripwireTriggered {
            #expect(error.result.guardrail.name == "block_output")
        }

        #expect(await recorder.values == ["invoke", "guardrail"])
    }

    @Test
    func outputRejectStopsLaterGuardrails() async throws {
        let recorder = ToolGuardrailRecorder()
        let allow = ToolOutputGuardrail<Void>(name: "allow") { _ in
            await recorder.append("allow")
            return .allow()
        }
        let reject = ToolOutputGuardrail<Void>(name: "reject") { _ in
            await recorder.append("reject")
            return .rejectContent("replacement")
        }
        let later = ToolOutputGuardrail<Void>(name: "later") { _ in
            await recorder.append("later")
            return .allow()
        }
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            outputGuardrails: [allow, reject, later]
        ) { _, _ in
            "raw"
        }
        let result = try await runToolLoop(tool: tool)

        #expect(await recorder.values == ["allow", "reject"])
        #expect(result.toolOutputGuardrailResults.map(\.guardrail.name) == ["allow", "reject"])
        #expect(result.output.contains(.functionCallOutput(callID: "call_1", output: "replacement")))
    }

    @Test
    func guardrailClosureThrowIsWrapped() async throws {
        let guardrail = ToolInputGuardrail<Void>(name: "throws") { _ in
            throw ToolGuardrailTestError()
        }
        let model = toolLoopModel()
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            inputGuardrails: [guardrail]
        ) { _, _ in
            "unused"
        }
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])

        do {
            _ = try await Runner().run(agent, input: "go", context: ())
            Issue.record("Expected tool guardrail execution failure")
        } catch let error as ToolGuardrailExecutionFailed {
            #expect(error.guardrail == metadata(kind: .input, name: "throws"))
            #expect(error.message.contains("ToolGuardrailTestError"))
        }
    }

    @Test
    func streamingInputRejectEmitsToolCallAndToolOutputEvents() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "lookup", arguments: "{}")]
            )),
        ])
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_2", outputText: "Done")),
        ])
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            inputGuardrails: [ToolInputGuardrail(name: "reject") { _ in .rejectContent("blocked") }]
        ) { _, _ in
            "unused"
        }
        let stream = await Runner().runStreamed(
            TextAgent<Void>(name: "test", model: model, functionTools: [tool]),
            input: "go",
            context: ()
        )

        let events = try await collect(stream)

        #expect(runItemNames(in: events) == [.toolCalled, .toolOutput, .messageOutputCreated])
        let result = try #require(await stream.finalResult)
        #expect(result.output.contains(.functionCallOutput(callID: "call_1", output: "blocked")))
    }

    @Test
    func streamingOutputThrowFailsBeforeToolOutputEvent() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "lookup", arguments: "{}")]
            )),
        ])
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            outputGuardrails: [ToolOutputGuardrail(name: "block") { _ in .throwException() }]
        ) { _, _ in
            "raw"
        }
        let stream = await Runner().runStreamed(
            TextAgent<Void>(name: "test", model: model, functionTools: [tool]),
            input: "go",
            context: ()
        )

        var names: [RunItemStreamEventName] = []
        do {
            for try await event in stream {
                if case let .runItemStreamEvent(runItemEvent) = event {
                    names.append(runItemEvent.name)
                }
            }
            Issue.record("Expected tool output guardrail tripwire")
        } catch is ToolOutputGuardrailTripwireTriggered {
            #expect(names == [.toolCalled])
        }
    }

    @Test
    func sessionPersistsRejectedOutputButNotTripwireOutput() async throws {
        let rejectedSession = MemorySession()
        let rejectTool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            inputGuardrails: [ToolInputGuardrail(name: "reject") { _ in .rejectContent("blocked") }]
        ) { _, _ in
            "unused"
        }
        _ = try await runToolLoop(tool: rejectTool, session: rejectedSession)
        #expect(try await rejectedSession.getItems(limit: nil).contains(.functionCallOutput(
            callID: "call_1",
            output: "blocked"
        )))

        let tripwireSession = MemorySession()
        let tripwireModel = toolLoopModel()
        let tripwireTool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            outputGuardrails: [ToolOutputGuardrail(name: "block") { _ in .throwException() }]
        ) { _, _ in
            "raw"
        }
        let agent = TextAgent<Void>(name: "test", model: tripwireModel, functionTools: [tripwireTool])
        do {
            _ = try await Runner().run(agent, input: "go", context: (), session: tripwireSession)
            Issue.record("Expected tool output guardrail tripwire")
        } catch is ToolOutputGuardrailTripwireTriggered {}
        #expect(try await tripwireSession.getItems(limit: nil).isEmpty)
    }

    private func runToolLoop(tool: FunctionTool<Void>, session: MemorySession? = nil) async throws -> RunResult<Void, String> {
        let model = toolLoopModel()
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])
        return try await Runner().run(agent, input: "go", context: (), session: session)
    }

    private func toolLoopModel() -> FakeModel {
        FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "lookup", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
    }

    private func collect<Context: Sendable, Output: Sendable>(
        _ stream: RunResultStream<Context, Output>
    ) async throws -> [RunStreamEvent<Context, Output>] {
        var events: [RunStreamEvent<Context, Output>] = []
        for try await event in stream {
            events.append(event)
        }
        return events
    }

    private func runItemNames<Context: Sendable, Output: Sendable>(
        in events: [RunStreamEvent<Context, Output>]
    ) -> [RunItemStreamEventName] {
        events.compactMap { event in
            guard case let .runItemStreamEvent(runItemEvent) = event else {
                return nil
            }
            return runItemEvent.name
        }
    }

    private var objectSchema: JSONSchema {
        [
            "type": .string("object"),
            "properties": .object([:]),
            "additionalProperties": .bool(false),
        ]
    }
}

private func metadata(kind: ToolGuardrailKind, name: String) -> ToolGuardrailMetadata {
    ToolGuardrailMetadata(
        kind: kind,
        name: name,
        toolName: "lookup",
        callID: "call_1",
        agent: RunItemAgent(name: "test")
    )
}

private actor ToolGuardrailRecorder {
    private(set) var values: [String] = []

    func append(_ value: String) {
        values.append(value)
    }
}

private struct ToolGuardrailTestError: Error {}

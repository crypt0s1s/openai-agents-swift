import OpenAIAgentsCore
import OpenAIAgentsTesting
import Testing

@Suite
struct LifecycleTests {
    @Test
    func textFinalOutputRunCallsHooksInExactOrder() async throws {
        let recorder = LifecycleRecorder()
        let model = FakeModel(responses: [ModelResponse(responseID: "resp_1", outputText: "Done")])
        let hooks = RunHooks<Void, String>(
            onAgentStart: { _, _, input in
                #expect(input == [.message(role: "user", content: "Hi")])
                await recorder.append("run.agentStart")
            },
            onAgentEnd: { _, _, output in
                #expect(output == "Done")
                await recorder.append("run.agentEnd")
            },
            onLLMStart: { _, _, _ in await recorder.append("run.llmStart") },
            onLLMEnd: { _, _, response in
                #expect(response.outputText == "Done")
                await recorder.append("run.llmEnd")
            }
        )
        let agentHooks = AgentHooks<Void, String>(
            onStart: { _, _, _ in await recorder.append("agent.start") },
            onEnd: { _, _, _ in await recorder.append("agent.end") },
            onLLMStart: { _, _, _ in await recorder.append("agent.llmStart") },
            onLLMEnd: { _, _, _ in await recorder.append("agent.llmEnd") }
        )
        let agent = TextAgent<Void>(name: "test", model: model, hooks: agentHooks)

        _ = try await Runner().run(agent, input: "Hi", context: (), hooks: hooks)

        #expect(await recorder.values == [
            "run.agentStart",
            "agent.start",
            "run.llmStart",
            "agent.llmStart",
            "run.llmEnd",
            "agent.llmEnd",
            "run.agentEnd",
            "agent.end",
        ])
    }

    @Test
    func toolLoopCallsToolHooksAroundGuardrailsAndReplacementOutput() async throws {
        let recorder = LifecycleRecorder()
        let model = toolLoopModel(finalText: "Final")
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: lifecycleObjectSchema,
            inputGuardrails: [
                ToolInputGuardrail(name: "allow") { _ in
                    await recorder.append("input.allow")
                    return .allow()
                },
            ],
            outputGuardrails: [
                ToolOutputGuardrail(name: "replace") { _ in
                    await recorder.append("output.replace")
                    return .rejectContent("replacement")
                },
            ]
        ) { _, _ in
            await recorder.append("invoke")
            return "raw"
        }
        let hooks = RunHooks<Void, String>(
            onToolStart: { _, _, _, call in
                #expect(call.name == "lookup")
                await recorder.append("run.toolStart")
            },
            onToolEnd: { _, _, _, _, output in
                #expect(output == "replacement")
                await recorder.append("run.toolEnd")
            }
        )
        let agentHooks = AgentHooks<Void, String>(
            onToolStart: { _, _, _, _ in await recorder.append("agent.toolStart") },
            onToolEnd: { _, _, _, _, output in
                #expect(output == "replacement")
                await recorder.append("agent.toolEnd")
            }
        )
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool], hooks: agentHooks)

        let result = try await Runner().run(agent, input: "Use tool", context: (), hooks: hooks)

        #expect(await recorder.values == [
            "input.allow",
            "run.toolStart",
            "agent.toolStart",
            "invoke",
            "output.replace",
            "run.toolEnd",
            "agent.toolEnd",
        ])
        #expect(result.output.contains(.functionCallOutput(callID: "call_1", output: "replacement")))
    }

    @Test
    func toolInputGuardrailRejectionSkipsToolHooksAndUsesRejectedContent() async throws {
        let recorder = LifecycleRecorder()
        let model = toolLoopModel(finalText: "Final")
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: lifecycleObjectSchema,
            inputGuardrails: [
                ToolInputGuardrail(name: "reject") { _ in
                    await recorder.append("input.reject")
                    return .rejectContent("blocked")
                },
            ]
        ) { _, _ in
            await recorder.append("invoke")
            return "unused"
        }
        let hooks = RunHooks<Void, String>(
            onToolStart: { _, _, _, _ in await recorder.append("run.toolStart") },
            onToolEnd: { _, _, _, _, _ in await recorder.append("run.toolEnd") }
        )
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])

        let result = try await Runner().run(agent, input: "Use tool", context: (), hooks: hooks)

        #expect(await recorder.values == ["input.reject"])
        #expect(result.output.contains(.functionCallOutput(callID: "call_1", output: "blocked")))
        let requests = await model.requests
        #expect(requests[1].input == .functionCallOutputs([
            FunctionCallOutput(callID: "call_1", output: "blocked"),
        ]))
    }

    @Test
    func handoffOrderCallsSourceHookBeforeTargetStartAndTargetFinalEnd() async throws {
        let recorder = LifecycleRecorder()
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            ),
        ])
        let targetModel = FakeModel(responses: [ModelResponse(responseID: "resp_2", outputText: "Target answer")])
        let target = TextAgent<Void>(
            name: "Target",
            model: targetModel,
            hooks: AgentHooks(
                onStart: { _, agent, _ in await recorder.append("\(agent.name).start") },
                onEnd: { _, agent, _ in await recorder.append("\(agent.name).end") }
            )
        )
        let sourceHooks = AgentHooks<Void, String>(
            onStart: { _, agent, _ in await recorder.append("\(agent.name).start") },
            onLLMStart: { _, agent, _ in await recorder.append("\(agent.name).llmStart") },
            onLLMEnd: { _, agent, _ in await recorder.append("\(agent.name).llmEnd") },
            onHandoff: { _, source, target in await recorder.append("\(source.name).handoff.\(target.name)") }
        )
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            handoffs: [Handoff(agent: target)],
            hooks: sourceHooks
        )

        let result = try await Runner().run(source, input: "Transfer", context: ())

        #expect(result.lastAgent.name == "Target")
        #expect(await recorder.values == [
            "Source.start",
            "Source.llmStart",
            "Source.llmEnd",
            "Source.handoff.Target",
            "Target.start",
            "Target.end",
        ])
    }

    @Test
    func streamingFinalTextCallsLifecycleAndLLMEndReceivesCompletedResponse() async throws {
        let recorder = LifecycleRecorder()
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .textDelta("Hel"),
            .completed(ModelResponse(responseID: "resp_1", outputText: "Hello")),
        ])
        let hooks = RunHooks<Void, String>(
            onAgentStart: { _, _, _ in await recorder.append("run.agentStart") },
            onAgentEnd: { _, _, _ in await recorder.append("run.agentEnd") },
            onLLMStart: { _, _, _ in await recorder.append("run.llmStart") },
            onLLMEnd: { _, _, response in
                #expect(response == ModelResponse(responseID: "resp_1", outputText: "Hello"))
                await recorder.append("run.llmEnd")
            }
        )
        let agent = TextAgent<Void>(name: "test", model: model)
        let stream: RunResultStream<Void, String> = await Runner().runStreamed(agent, input: "Hi", context: (), hooks: hooks)

        _ = try await collect(stream)

        #expect(await recorder.values == ["run.agentStart", "run.llmStart", "run.llmEnd", "run.agentEnd"])
    }

    @Test
    func streamingWithoutCompletedResponseSkipsLLMEndAndAgentEnd() async throws {
        let recorder = LifecycleRecorder()
        let model = FakeModel()
        await model.enqueueStreamResponse([.textDelta("partial")])
        let hooks = RunHooks<Void, String>(
            onAgentEnd: { _, _, _ in await recorder.append("run.agentEnd") },
            onLLMStart: { _, _, _ in await recorder.append("run.llmStart") },
            onLLMEnd: { _, _, _ in await recorder.append("run.llmEnd") }
        )
        let stream: RunResultStream<Void, String> = await Runner().runStreamed(
            TextAgent<Void>(name: "test", model: model),
            input: "Hi",
            context: (),
            hooks: hooks
        )

        do {
            _ = try await collect(stream)
            Issue.record("Expected missing final output")
        } catch AgentError.missingFinalOutput {}

        #expect(await recorder.values == ["run.llmStart"])
    }

    @Test
    func hookThrowingAbortsAtImportantPhases() async throws {
        try await expectLifecycleFailure(
            hooks: RunHooks(onAgentStart: { _, _, _ in throw LifecycleTestError() })
        )
        try await expectLifecycleFailure(
            hooks: RunHooks(onLLMStart: { _, _, _ in throw LifecycleTestError() })
        )
        try await expectLifecycleFailure(
            model: toolLoopModel(),
            agentTools: [throwingHookTool()],
            hooks: RunHooks(onToolStart: { _, _, _, _ in throw LifecycleTestError() })
        )
        try await expectLifecycleFailure(
            model: toolLoopModel(),
            agentTools: [throwingHookTool()],
            hooks: RunHooks(onToolEnd: { _, _, _, _, _ in throw LifecycleTestError() })
        )
        try await expectLifecycleFailure(
            model: handoffModel(),
            handoffs: [Handoff(agent: TextAgent<Void>(name: "Target", model: FakeModel()))],
            hooks: RunHooks(onHandoff: { _, _, _ in throw LifecycleTestError() })
        )
        try await expectLifecycleFailure(
            hooks: RunHooks(onAgentEnd: { _, _, _ in throw LifecycleTestError() })
        )
    }

    @Test
    func sameOutputHandoffAgentHooksWork() async throws {
        let recorder = LifecycleRecorder()
        let sourceModel = handoffModel()
        let targetModel = FakeModel(responses: [ModelResponse(responseID: "resp_2", outputText: "Done")])
        let target = TextAgent<Void>(
            name: "Target",
            model: targetModel,
            hooks: AgentHooks(
                onStart: { _, agent, _ in await recorder.append("\(agent.name).start") },
                onEnd: { _, agent, output in await recorder.append("\(agent.name).end.\(output)") }
            )
        )
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            handoffs: [Handoff(agent: target)]
        )

        _ = try await Runner().run(source, input: "Transfer", context: ())

        #expect(await recorder.values == ["Target.start", "Target.end.Done"])
    }

    private func expectLifecycleFailure(
        model: FakeModel = FakeModel(responses: [ModelResponse(responseID: "resp_1", outputText: "Done")]),
        agentTools: [FunctionTool<Void>] = [],
        handoffs: [Handoff<Void, String>] = [],
        hooks: RunHooks<Void, String>
    ) async throws {
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: agentTools, handoffs: handoffs)
        do {
            _ = try await Runner().run(agent, input: "Hi", context: (), hooks: hooks)
            Issue.record("Expected lifecycle hook failure")
        } catch is LifecycleTestError {}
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
}

private let lifecycleObjectSchema: JSONSchema = [
    "type": .string("object"),
    "properties": .object([:]),
    "additionalProperties": .bool(false),
]

private func toolLoopModel(finalText: String = "Done") -> FakeModel {
    FakeModel(responses: [
        ModelResponse(
            responseID: "resp_1",
            functionCalls: [FunctionCall(callID: "call_1", name: "lookup", arguments: "{}")]
        ),
        ModelResponse(responseID: "resp_2", outputText: finalText),
    ])
}

private func handoffModel() -> FakeModel {
    FakeModel(responses: [
        ModelResponse(
            responseID: "resp_1",
            functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
        ),
    ])
}

private func throwingHookTool() -> FunctionTool<Void> {
    FunctionTool<Void>(name: "lookup", parameters: lifecycleObjectSchema) { _, _ in "ok" }
}

private actor LifecycleRecorder {
    private(set) var values: [String] = []

    func append(_ value: String) {
        values.append(value)
    }
}

private struct LifecycleTestError: Error {}

import OpenAIAgentsCore
import OpenAIAgentsTesting
import Testing

@Suite
struct TracingTests {
    @Test
    func successfulRunEmitsTraceTaskTurnResponseWithParentsAndUsage() async throws {
        let processor = InMemoryTraceProcessor()
        let usage = Usage(requests: 1, inputTokens: 2, outputTokens: 3, totalTokens: 5)
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Hello", usage: usage),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let runner = Runner(tracing: TracingConfiguration(isEnabled: true, processors: [processor]))

        let result = try await runner.run(agent, input: "Hi", context: ())

        #expect(result.finalOutput == "Hello")
        let events = await processor.events
        #expect(events.count == 10)
        let startedTrace = try #require(firstTraceStart(in: events))
        let endedTrace = try #require(firstTraceEnd(in: events))
        let task = try #require(spanEnd(in: events, matching: { if case .task = $0.data { true } else { false } }))
        let agentSpan = try #require(spanEnd(in: events, matching: { if case .agent = $0.data { true } else { false } }))
        let turn = try #require(spanEnd(in: events, matching: { if case .turn = $0.data { true } else { false } }))
        let response = try #require(spanEnd(in: events, matching: { if case .response = $0.data { true } else { false } }))

        #expect(endedTrace.id == startedTrace.id)
        #expect(endedTrace.endedAt != nil)
        #expect(task.traceID == startedTrace.id)
        #expect(task.parentID == nil)
        #expect(agentSpan.parentID == task.id)
        #expect(turn.parentID == agentSpan.id)
        #expect(response.parentID == turn.id)
        #expect(response.data.usage == expectedUsage)
        #expect(turn.data.usage == expectedUsage)
        #expect(task.data.usage == expectedUsage)
    }

    @Test
    func successfulRunStreamedEmitsEquivalentTraceAndClosesAfterCompletion() async throws {
        let processor = InMemoryTraceProcessor()
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .textDelta("Hel"),
            .completed(ModelResponse(
                responseID: "resp_1",
                outputText: "Hello",
                usage: Usage(requests: 1, inputTokens: 4, outputTokens: 6, totalTokens: 10)
            )),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let runner = Runner(tracing: TracingConfiguration(isEnabled: true, processors: [processor]))

        let stream = await runner.runStreamed(agent, input: "Hi", context: ())
        _ = try await collect(stream)

        let result = try #require(await stream.finalResult)
        #expect(result.finalOutput == "Hello")
        let events = await processor.events
        #expect(events.count == 10)
        let task = try #require(spanEnd(in: events, matching: { if case .task = $0.data { true } else { false } }))
        let agentSpan = try #require(spanEnd(in: events, matching: { if case .agent = $0.data { true } else { false } }))
        let turn = try #require(spanEnd(in: events, matching: { if case .turn = $0.data { true } else { false } }))
        let response = try #require(spanEnd(in: events, matching: { if case .response = $0.data { true } else { false } }))
        #expect(response.parentID == turn.id)
        #expect(turn.parentID == agentSpan.id)
        #expect(agentSpan.parentID == task.id)
        #expect(response.data.usage == Usage(
            requests: 1,
            inputTokens: 4,
            outputTokens: 6,
            totalTokens: 10,
            requestUsageEntries: [
                RequestUsage(inputTokens: 4, outputTokens: 6, totalTokens: 10),
            ]
        ))
        #expect(firstTraceEnd(in: events)?.endedAt != nil)
    }

    @Test
    func modelErrorClosesOpenSpansAndTraceWithMetadataAndPreservesError() async throws {
        let processor = InMemoryTraceProcessor()
        let model = ThrowingModel(error: ModelFailure())
        let agent = TextAgent<Void>(name: "test", model: model)
        let runner = Runner(tracing: TracingConfiguration(isEnabled: true, processors: [processor]))

        await #expect(throws: ModelFailure.self) {
            _ = try await runner.run(agent, input: "Hi", context: ())
        }

        let events = await processor.events
        let trace = try #require(firstTraceEnd(in: events))
        let task = try #require(spanEnd(in: events, matching: { if case .task = $0.data { true } else { false } }))
        let turn = try #require(spanEnd(in: events, matching: { if case .turn = $0.data { true } else { false } }))
        let response = try #require(spanEnd(in: events, matching: { if case .response = $0.data { true } else { false } }))
        #expect(trace.error?.type.contains("ModelFailure") == true)
        #expect(task.error?.type.contains("ModelFailure") == true)
        #expect(turn.error?.type.contains("ModelFailure") == true)
        #expect(response.error?.type.contains("ModelFailure") == true)
        #expect(response.endedAt != nil)
        #expect(turn.endedAt != nil)
        #expect(task.endedAt != nil)
    }

    @Test
    func processorFailureDoesNotFailRun() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Hello"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let runner = Runner(tracing: TracingConfiguration(
            isEnabled: true,
            processors: [FailingTraceProcessor()]
        ))

        let result = try await runner.run(agent, input: "Hi", context: ())

        #expect(result.finalOutput == "Hello")
    }

    @Test
    func disabledTracingEmitsNoProcessorEvents() async throws {
        let processor = InMemoryTraceProcessor()
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Hello"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let runner = Runner(tracing: TracingConfiguration(isEnabled: false, processors: [processor]))

        _ = try await runner.run(agent, input: "Hi", context: ())

        #expect(await processor.events.isEmpty)
    }

    @Test
    func defaultNoOpTracingRequiresNoSetup() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Hello"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let result = try await Runner().run(agent, input: "Hi", context: ())

        #expect(result.finalOutput == "Hello")
    }

    @Test
    func sensitiveFieldsAreRedactedByDefaultAndIncludedWhenEnabled() async throws {
        let redactedProcessor = InMemoryTraceProcessor()
        let redactedModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Secret output"),
        ])
        let redactedAgent = TextAgent<Void>(name: "test", model: redactedModel)
        _ = try await Runner(tracing: TracingConfiguration(
            isEnabled: true,
            processors: [redactedProcessor]
        )).run(redactedAgent, input: "Secret input", context: ())

        let redactedTask = try #require(spanEnd(in: await redactedProcessor.events) {
            if case .task = $0.data { true } else { false }
        })
        let redactedResponse = try #require(spanEnd(in: await redactedProcessor.events) {
            if case .response = $0.data { true } else { false }
        })
        if case .task(let data) = redactedTask.data {
            #expect(data.input == nil)
            #expect(data.finalOutput == nil)
        }
        if case .response(let data) = redactedResponse.data {
            #expect(data.outputText == nil)
        }

        let sensitiveProcessor = InMemoryTraceProcessor()
        let sensitiveModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Secret output"),
        ])
        let sensitiveAgent = TextAgent<Void>(name: "test", model: sensitiveModel)
        _ = try await Runner(tracing: TracingConfiguration(
            isEnabled: true,
            includeSensitiveData: true,
            processors: [sensitiveProcessor]
        )).run(sensitiveAgent, input: "Secret input", context: ())

        let sensitiveTask = try #require(spanEnd(in: await sensitiveProcessor.events) {
            if case .task = $0.data { true } else { false }
        })
        let sensitiveResponse = try #require(spanEnd(in: await sensitiveProcessor.events) {
            if case .response = $0.data { true } else { false }
        })
        if case .task(let data) = sensitiveTask.data {
            #expect(data.input == "Secret input")
            #expect(data.finalOutput == "Secret output")
        }
        if case .response(let data) = sensitiveResponse.data {
            #expect(data.outputText == "Secret output")
        }
    }

    @Test
    func agentSpanMetadataIncludesToolsHandoffsAndOutputType() async throws {
        let processor = InMemoryTraceProcessor()
        let target = Agent<Void, Int>(
            name: "target",
            model: FakeModel(responses: [ModelResponse(outputText: "1")]),
            outputSchema: OutputSchema(name: "integer", schema: emptyStrictObjectSchema) { _ in 1 }
        )
        let tool = FunctionTool<Void>(name: "lookup", parameters: emptyStrictObjectSchema) { _, _ in "ok" }
        let disabledTool = FunctionTool<Void>(
            name: "disabled",
            parameters: emptyStrictObjectSchema,
            isEnabled: false
        ) { _, _ in "no" }
        let model = FakeModel(responses: [ModelResponse(responseID: "resp_1", outputText: "1")])
        let agent = Agent<Void, Int>(
            name: "source",
            model: model,
            functionTools: [tool, disabledTool],
            handoffs: [Handoff(agent: target)],
            outputSchema: OutputSchema(name: "integer", schema: emptyStrictObjectSchema) { _ in 1 }
        )

        _ = try await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [processor]))
            .run(agent, input: "Hi", context: ())

        let span = try #require(spanEnd(in: await processor.events) { if case .agent = $0.data { true } else { false } })
        if case .agent(let data) = span.data {
            #expect(data.name == "source")
            #expect(data.tools == ["lookup"])
            #expect(data.handoffs == ["target"])
            #expect(data.outputType == "Int")
        }
    }

    @Test
    func streamedAgentSpanMetadataIncludesToolsHandoffsAndOutputType() async throws {
        let processor = InMemoryTraceProcessor()
        let target = Agent<Void, Int>(
            name: "target",
            model: FakeModel(responses: [ModelResponse(outputText: "1")]),
            outputSchema: OutputSchema(name: "integer", schema: emptyStrictObjectSchema) { _ in 1 }
        )
        let tool = FunctionTool<Void>(name: "lookup", parameters: emptyStrictObjectSchema) { _, _ in "ok" }
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "1")),
        ])
        let agent = Agent<Void, Int>(
            name: "source",
            model: model,
            functionTools: [tool],
            handoffs: [Handoff(agent: target)],
            outputSchema: OutputSchema(name: "integer", schema: emptyStrictObjectSchema) { _ in 1 }
        )

        let stream = await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [processor]))
            .runStreamed(agent, input: "Hi", context: ())
        _ = try await collect(stream)

        let span = try #require(spanEnd(in: await processor.events) { if case .agent = $0.data { true } else { false } })
        if case .agent(let data) = span.data {
            #expect(data.name == "source")
            #expect(data.tools == ["lookup"])
            #expect(data.handoffs == ["target"])
            #expect(data.outputType == "Int")
        }
    }

    @Test
    func functionSpanWrapsToolInvocationAndRespectsSensitiveDataSetting() async throws {
        let redactedProcessor = InMemoryTraceProcessor()
        let redactedModel = FakeModel(responses: [
            ModelResponse(functionCalls: [FunctionCall(callID: "call_1", name: "lookup", arguments: #"{"q":"secret"}"#)]),
            ModelResponse(outputText: "done"),
        ])
        let tool = FunctionTool<Void>(name: "lookup", parameters: emptyStrictObjectSchema) { _, _ in "secret-output" }
        let agent = TextAgent<Void>(name: "test", model: redactedModel, functionTools: [tool])

        _ = try await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [redactedProcessor]))
            .run(agent, input: "Hi", context: ())

        let redactedFunction = try #require(spanEnd(in: await redactedProcessor.events) {
            if case .function = $0.data { true } else { false }
        })
        if case .function(let data) = redactedFunction.data {
            #expect(data.name == "lookup")
            #expect(data.arguments == nil)
            #expect(data.output == nil)
        }

        let sensitiveProcessor = InMemoryTraceProcessor()
        let sensitiveModel = FakeModel(responses: [
            ModelResponse(functionCalls: [FunctionCall(callID: "call_1", name: "lookup", arguments: #"{"q":"secret"}"#)]),
            ModelResponse(outputText: "done"),
        ])
        let sensitiveAgent = TextAgent<Void>(name: "test", model: sensitiveModel, functionTools: [tool])

        _ = try await Runner(tracing: TracingConfiguration(
            isEnabled: true,
            includeSensitiveData: true,
            processors: [sensitiveProcessor]
        )).run(sensitiveAgent, input: "Hi", context: ())

        let sensitiveFunction = try #require(spanEnd(in: await sensitiveProcessor.events) {
            if case .function = $0.data { true } else { false }
        })
        if case .function(let data) = sensitiveFunction.data {
            #expect(data.arguments == #"{"q":"secret"}"#)
            #expect(data.output == "secret-output")
        }
    }

    @Test
    func streamedFunctionSpanWrapsToolInvocation() async throws {
        let processor = InMemoryTraceProcessor()
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(functionCalls: [
                FunctionCall(callID: "call_1", name: "lookup", arguments: "{}"),
            ])),
        ])
        await model.enqueueStreamResponse([
            .completed(ModelResponse(outputText: "done")),
        ])
        let tool = FunctionTool<Void>(name: "lookup", parameters: emptyStrictObjectSchema) { _, _ in "ok" }
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])

        let stream = await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [processor]))
            .runStreamed(agent, input: "Hi", context: ())
        _ = try await collect(stream)

        let function = try #require(spanEnd(in: await processor.events) {
            if case .function = $0.data { true } else { false }
        })
        let turn = try #require(spanEnd(in: await processor.events) {
            if case .turn(let data) = $0.data { data.index == 0 } else { false }
        })
        #expect(function.parentID == turn.id)
    }

    @Test
    func handoffSpanRecordsSourceAndResolvedTargetAndClosesBeforeTargetAgentSpan() async throws {
        let processor = InMemoryTraceProcessor()
        let targetModel = FakeModel(responses: [ModelResponse(outputText: "done")])
        let target = TextAgent<Void>(name: "target", model: targetModel)
        let sourceModel = FakeModel(responses: [
            ModelResponse(functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]),
        ])
        let source = TextAgent<Void>(name: "source", model: sourceModel, handoffs: [Handoff(agent: target)])

        _ = try await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [processor]))
            .run(source, input: "Hi", context: ())

        let events = await processor.events
        let handoff = try #require(spanEnd(in: events) { if case .handoff = $0.data { true } else { false } })
        if case .handoff(let data) = handoff.data {
            #expect(data.fromAgent == "source")
            #expect(data.toAgent == "target")
        }
        let sourceAgentEndIndex = try #require(eventIndex(in: events) {
            if case .spanEnd(let span) = $0, case .agent(let data) = span.data { data.name == "source" } else { false }
        })
        let targetAgentStartIndex = try #require(eventIndex(in: events) {
            if case .spanStart(let span) = $0, case .agent(let data) = span.data { data.name == "target" } else { false }
        })
        #expect(sourceAgentEndIndex < targetAgentStartIndex)
    }

    @Test
    func inputAndOutputGuardrailSpansRecordTriggeredAndParentage() async throws {
        let inputProcessor = InMemoryTraceProcessor()
        let inputGuardrail = InputGuardrail<Void, String>(name: "input-check") { _, _, _ in
            GuardrailFunctionOutput(tripwireTriggered: true)
        }
        let inputAgent = TextAgent<Void>(name: "test", model: FakeModel())

        await #expect(throws: InputGuardrailTripwireTriggered.self) {
            _ = try await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [inputProcessor]))
                .run(inputAgent, input: "Hi", context: (), inputGuardrails: [inputGuardrail])
        }

        let inputEvents = await inputProcessor.events
        let inputTask = try #require(spanEnd(in: inputEvents) { if case .task = $0.data { true } else { false } })
        let inputSpan = try #require(spanEnd(in: inputEvents) { if case .guardrail = $0.data { true } else { false } })
        #expect(inputSpan.parentID == inputTask.id)
        #expect(inputSpan.error?.type.contains("InputGuardrailTripwireTriggered") == true)
        if case .guardrail(let data) = inputSpan.data {
            #expect(data.name == "input-check")
            #expect(data.kind == .input)
            #expect(data.triggered)
        }

        let outputProcessor = InMemoryTraceProcessor()
        let outputGuardrail = OutputGuardrail<Void, String>(name: "output-check") { _, _, _ in
            GuardrailFunctionOutput(tripwireTriggered: true)
        }
        let outputAgent = TextAgent<Void>(
            name: "test",
            model: FakeModel(responses: [ModelResponse(outputText: "blocked")])
        )

        await #expect(throws: OutputGuardrailTripwireTriggered<String>.self) {
            _ = try await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [outputProcessor]))
                .run(outputAgent, input: "Hi", context: (), outputGuardrails: [outputGuardrail])
        }

        let outputEvents = await outputProcessor.events
        let outputTurn = try #require(spanEnd(in: outputEvents) { if case .turn = $0.data { true } else { false } })
        let outputSpan = try #require(spanEnd(in: outputEvents) { if case .guardrail = $0.data { true } else { false } })
        #expect(outputSpan.parentID == outputTurn.id)
        #expect(outputSpan.error?.type.contains("OutputGuardrailTripwireTriggered") == true)
        if case .guardrail(let data) = outputSpan.data {
            #expect(data.name == "output-check")
            #expect(data.kind == .output)
            #expect(data.triggered)
        }
    }

    @Test
    func actionErrorsCloseSpansAndAttachErrorsToActionTurnTaskAndTrace() async throws {
        let toolProcessor = InMemoryTraceProcessor()
        let toolModel = FakeModel(responses: [
            ModelResponse(functionCalls: [FunctionCall(callID: "call_1", name: "boom", arguments: "{}")]),
        ])
        let tool = FunctionTool<Void>(name: "boom", parameters: emptyStrictObjectSchema) { _, _ in
            throw ToolFailure()
        }
        let toolAgent = TextAgent<Void>(name: "test", model: toolModel, functionTools: [tool])

        await #expect(throws: AgentError.self) {
            _ = try await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [toolProcessor]))
                .run(toolAgent, input: "Hi", context: ())
        }

        let toolEvents = await toolProcessor.events
        let function = try #require(spanEnd(in: toolEvents) { if case .function = $0.data { true } else { false } })
        let toolTurn = try #require(spanEnd(in: toolEvents) { if case .turn = $0.data { true } else { false } })
        let toolTask = try #require(spanEnd(in: toolEvents) { if case .task = $0.data { true } else { false } })
        #expect(function.error?.type.contains("AgentError") == true)
        #expect(toolTurn.error?.type.contains("AgentError") == true)
        #expect(toolTask.error?.type.contains("AgentError") == true)
        #expect(firstTraceEnd(in: toolEvents)?.error?.type.contains("AgentError") == true)

        let handoffProcessor = InMemoryTraceProcessor()
        let handoffModel = FakeModel(responses: [
            ModelResponse(functionCalls: [FunctionCall(callID: "call_1", name: "transfer", arguments: "{}")]),
        ])
        let handoff = Handoff<Void, String>(
            toolName: "transfer",
            toolDescription: "Transfer",
            agentName: "target",
            isEnabled: { _, _ in true }
        ) { _, _ in
            throw HandoffFailure()
        }
        let handoffAgent = TextAgent<Void>(name: "source", model: handoffModel, handoffs: [handoff])

        await #expect(throws: HandoffFailure.self) {
            _ = try await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [handoffProcessor]))
                .run(handoffAgent, input: "Hi", context: ())
        }

        let handoffEvents = await handoffProcessor.events
        let handoffSpan = try #require(spanEnd(in: handoffEvents) { if case .handoff = $0.data { true } else { false } })
        let handoffTurn = try #require(spanEnd(in: handoffEvents) { if case .turn = $0.data { true } else { false } })
        let handoffTask = try #require(spanEnd(in: handoffEvents) { if case .task = $0.data { true } else { false } })
        #expect(handoffSpan.error?.type.contains("HandoffFailure") == true)
        #expect(handoffTurn.error?.type.contains("HandoffFailure") == true)
        #expect(handoffTask.error?.type.contains("HandoffFailure") == true)
        #expect(firstTraceEnd(in: handoffEvents)?.error?.type.contains("HandoffFailure") == true)
    }

    @Test
    func guardrailExecutionErrorsCloseGuardrailSpanAndAttachErrorsUpstream() async throws {
        let processor = InMemoryTraceProcessor()
        let guardrail = InputGuardrail<Void, String>(name: "input-check") { _, _, _ in
            throw GuardrailFailure()
        }
        let agent = TextAgent<Void>(name: "test", model: FakeModel())

        await #expect(throws: GuardrailExecutionFailed.self) {
            _ = try await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [processor]))
                .run(agent, input: "Hi", context: (), inputGuardrails: [guardrail])
        }

        let events = await processor.events
        let guardrailSpan = try #require(spanEnd(in: events) { if case .guardrail = $0.data { true } else { false } })
        let task = try #require(spanEnd(in: events) { if case .task = $0.data { true } else { false } })
        #expect(guardrailSpan.error?.type.contains("GuardrailExecutionFailed") == true)
        #expect(task.error?.type.contains("GuardrailExecutionFailed") == true)
        #expect(firstTraceEnd(in: events)?.error?.type.contains("GuardrailExecutionFailed") == true)
    }

    @Test
    func streamingSpanParentRelationshipsMatchNonStreamingShape() async throws {
        let nonStreamingProcessor = InMemoryTraceProcessor()
        let nonStreamingModel = FakeModel(responses: [ModelResponse(responseID: "resp_1", outputText: "Hello")])
        let nonStreamingAgent = TextAgent<Void>(name: "test", model: nonStreamingModel)
        _ = try await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [nonStreamingProcessor]))
            .run(nonStreamingAgent, input: "Hi", context: ())

        let streamingProcessor = InMemoryTraceProcessor()
        let streamingModel = FakeModel()
        await streamingModel.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Hello")),
        ])
        let streamingAgent = TextAgent<Void>(name: "test", model: streamingModel)
        let stream = await Runner(tracing: TracingConfiguration(isEnabled: true, processors: [streamingProcessor]))
            .runStreamed(streamingAgent, input: "Hi", context: ())
        _ = try await collect(stream)

        #expect(spanShape(from: await nonStreamingProcessor.events) == spanShape(from: await streamingProcessor.events))
    }

    private var expectedUsage: Usage {
        Usage(
            requests: 1,
            inputTokens: 2,
            outputTokens: 3,
            totalTokens: 5,
            requestUsageEntries: [
                RequestUsage(inputTokens: 2, outputTokens: 3, totalTokens: 5),
            ]
        )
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

    private func firstTraceStart(in events: [InMemoryTraceProcessor.Event]) -> Trace? {
        for event in events {
            if case .traceStart(let trace) = event {
                return trace
            }
        }
        return nil
    }

    private func firstTraceEnd(in events: [InMemoryTraceProcessor.Event]) -> Trace? {
        for event in events {
            if case .traceEnd(let trace) = event {
                return trace
            }
        }
        return nil
    }

    private func spanEnd(
        in events: [InMemoryTraceProcessor.Event],
        matching predicate: (Span) -> Bool
    ) -> Span? {
        for event in events {
            if case .spanEnd(let span) = event, predicate(span) {
                return span
            }
        }
        return nil
    }

    private func eventIndex(
        in events: [InMemoryTraceProcessor.Event],
        matching predicate: (InMemoryTraceProcessor.Event) -> Bool
    ) -> Int? {
        for (index, event) in events.enumerated() where predicate(event) {
            return index
        }
        return nil
    }

    private func spanShape(from events: [InMemoryTraceProcessor.Event]) -> [String] {
        let endedSpans = events.compactMap { event -> Span? in
            if case .spanEnd(let span) = event {
                return span
            }
            return nil
        }
        return endedSpans.map { span in
            let parentKind = endedSpans.first(where: { $0.id == span.parentID }).map(spanKind) ?? "nil"
            return "\(spanKind(span))<- \(parentKind)"
        }
    }

    private func spanKind(_ span: Span) -> String {
        switch span.data {
        case .task:
            "task"
        case .agent:
            "agent"
        case .turn:
            "turn"
        case .response:
            "response"
        case .function:
            "function"
        case .handoff:
            "handoff"
        case .guardrail:
            "guardrail"
        }
    }
}

private struct ModelFailure: Error {}
private struct ToolFailure: Error {}
private struct HandoffFailure: Error {}
private struct GuardrailFailure: Error {}

private actor ThrowingModel: Model {
    let error: any Error

    init(error: any Error) {
        self.error = error
    }

    func getResponse(_ request: ModelRequest) async throws -> ModelResponse {
        throw error
    }
}

private struct ProcessorFailure: Error {}

private struct FailingTraceProcessor: TraceProcessor {
    func onTraceStart(_ trace: Trace) async throws {
        throw ProcessorFailure()
    }

    func onTraceEnd(_ trace: Trace) async throws {
        throw ProcessorFailure()
    }

    func onSpanStart(_ span: Span) async throws {
        throw ProcessorFailure()
    }

    func onSpanEnd(_ span: Span) async throws {
        throw ProcessorFailure()
    }
}

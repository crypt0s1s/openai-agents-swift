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
        #expect(events.count == 8)
        let startedTrace = try #require(firstTraceStart(in: events))
        let endedTrace = try #require(firstTraceEnd(in: events))
        let task = try #require(spanEnd(in: events, matching: { if case .task = $0.data { true } else { false } }))
        let turn = try #require(spanEnd(in: events, matching: { if case .turn = $0.data { true } else { false } }))
        let response = try #require(spanEnd(in: events, matching: { if case .response = $0.data { true } else { false } }))

        #expect(endedTrace.id == startedTrace.id)
        #expect(endedTrace.endedAt != nil)
        #expect(task.traceID == startedTrace.id)
        #expect(task.parentID == nil)
        #expect(turn.parentID == task.id)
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
        #expect(events.count == 8)
        let task = try #require(spanEnd(in: events, matching: { if case .task = $0.data { true } else { false } }))
        let turn = try #require(spanEnd(in: events, matching: { if case .turn = $0.data { true } else { false } }))
        let response = try #require(spanEnd(in: events, matching: { if case .response = $0.data { true } else { false } }))
        #expect(response.parentID == turn.id)
        #expect(turn.parentID == task.id)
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
}

private struct ModelFailure: Error {}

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

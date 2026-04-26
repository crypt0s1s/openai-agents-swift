import OpenAIAgentsCore
import OpenAIAgentsTesting
import Testing

@Suite
struct RunnerStreamTests {
    @Test
    func inputGuardrailTripwirePreventsModelStreamingAndYieldsNoEvents() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "unused"),
        ])
        let guardrail = InputGuardrail<Void, String>(name: "block") { _, _, _ in
            GuardrailFunctionOutput(tripwireTriggered: true)
        }
        let agent = TextAgent<Void>(name: "test", model: model, inputGuardrails: [guardrail])
        let stream = await Runner().runStreamed(agent, input: "Hello", context: ())

        var eventCount = 0
        do {
            for try await _ in stream {
                eventCount += 1
            }
            Issue.record("Expected input guardrail tripwire")
        } catch is InputGuardrailTripwireTriggered {
            #expect(eventCount == 0)
        }

        #expect(await model.streamResponseCount == 0)
        #expect(await stream.finalResult == nil)
    }

    @Test
    func textDeltasAndCompletedResponseProduceFinalResult() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .textDelta("Hel"),
            .textDelta("lo"),
            .completed(ModelResponse(responseID: "resp_1", outputText: "Hello")),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let stream = await Runner().runStreamed(agent, input: "Hi", context: ())

        let events = try await collect(stream)

        #expect(events.count == 4)
        #expect(textDeltas(in: events) == ["Hel", "lo"])
        #expect(runItemNames(in: events) == [.messageOutputCreated])
        let result = try #require(await stream.finalResult)
        #expect(await stream.isComplete)
        #expect(result.finalOutput == "Hello")
        #expect(result.rawResponses == [ModelResponse(responseID: "resp_1", outputText: "Hello")])
        #expect(result.newItems == [
            .messageOutput(MessageOutputItem(agent: RunItemAgent(name: "test"), text: "Hello", responseID: "resp_1")),
        ])
    }

    @Test
    func streamedContentInputNormalizesToUserContentMessage() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Done")),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let input: [ModelInputContent] = [
            .text("Describe this."),
            .image(ModelInputImage(fileID: "file_image", detail: .auto)),
        ]

        let stream = await Runner().runStreamed(agent, input: input, context: ())
        _ = try await collect(stream)

        let expectedInput: ModelInput = .items([.contentMessage(role: "user", content: input)])
        let result = try #require(await stream.finalResult)
        #expect(result.modelInput == expectedInput)
        let requests = await model.requests
        #expect(requests.first?.input == expectedInput)
    }

    @Test
    func streamedRunResolvesDynamicInstructionsForModelRequestAndLLMStart() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Hello")),
        ])
        let recorder = StreamInstructionRecorder()
        let hooks = RunHooks<String, String>(
            onLLMStart: { _, _, request in
                await recorder.append("hook:\(request.systemInstructions ?? "nil")")
            }
        )
        let agent = TextAgent<String>(
            name: "streamed",
            dynamicInstructions: { context, agent in
                let instructions = "Stream \(context.context) for \(agent.name)"
                await recorder.append("resolver:\(instructions)")
                return instructions
            },
            model: model
        )
        let stream = await Runner().runStreamed(agent, input: "Hi", context: "ctx", hooks: hooks)

        _ = try await collect(stream)

        #expect(await recorder.values == [
            "resolver:Stream ctx for streamed",
            "hook:Stream ctx for streamed",
        ])
        let requests = await model.requests
        #expect(requests.first?.systemInstructions == "Stream ctx for streamed")
    }

    @Test
    func streamedRunResolvesDynamicPromptForModelRequestAndLLMStart() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Hello")),
        ])
        let recorder = StreamInstructionRecorder()
        let hooks = RunHooks<String, String>(
            onLLMStart: { _, _, request in
                await recorder.append("hook:\(request.prompt?.id ?? "nil")")
            }
        )
        let agent = TextAgent<String>(
            name: "streamed",
            dynamicPrompt: { context, agent in
                let prompt = Prompt(id: "pmpt_streamed", variables: [
                    "value": .string("\(context.context):\(agent.name)"),
                ])
                await recorder.append("resolver:\(prompt.id)")
                return prompt
            },
            model: model
        )
        let stream = await Runner().runStreamed(agent, input: "Hi", context: "ctx", hooks: hooks)

        _ = try await collect(stream)

        #expect(await recorder.values == [
            "resolver:pmpt_streamed",
            "hook:pmpt_streamed",
        ])
        let requests = await model.requests
        #expect(requests.first?.prompt == Prompt(id: "pmpt_streamed", variables: [
            "value": .string("ctx:streamed"),
        ]))
    }

    @Test
    func streamedRunForwardsConversationIDIntoModelRequest() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Hello")),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let stream = await Runner().runStreamed(agent, input: "Hi", context: (), conversationID: "conv_123")
        _ = try await collect(stream)

        let requests = await model.requests
        #expect(requests.first?.conversationID == "conv_123")
    }

    @Test
    func streamedRunSendsFileSearchToolAndRequestedIncludeToModel() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Done")),
        ])
        let fileSearch = FileSearchTool(
            vectorStoreIDs: ["vs_123"],
            maxNumResults: 8,
            includeSearchResults: true
        )
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [.fileSearch(fileSearch)]
        )

        let stream = await Runner().runStreamed(agent, input: "Search docs", context: ())
        _ = try await collect(stream)

        let requests = await model.requests
        #expect(requests.first?.tools == [.fileSearch(fileSearch)])
        #expect(requests.first?.include == [.fileSearchResults])
    }

    @Test
    func streamedRunSendsWebSearchToolAndRequestedIncludeToModel() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Done")),
        ])
        let webSearch = WebSearchTool(searchContextSize: .low, includeSources: true)
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [.webSearch(webSearch)]
        )

        let stream = await Runner().runStreamed(agent, input: "Search web", context: ())
        _ = try await collect(stream)

        let requests = await model.requests
        #expect(requests.first?.tools == [.webSearch(webSearch)])
        #expect(requests.first?.include == [.webSearchActionSources])
    }

    @Test
    func streamedRunSendsCodeInterpreterToolToModel() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Done")),
        ])
        let codeInterpreter = CodeInterpreterTool(container: .id("cntr_123"))
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [.codeInterpreter(codeInterpreter)]
        )

        let stream = await Runner().runStreamed(agent, input: "Run code", context: ())
        _ = try await collect(stream)

        let requests = await model.requests
        #expect(requests.first?.tools == [.codeInterpreter(codeInterpreter)])
        #expect(requests.first?.include.isEmpty == true)
    }

    @Test
    func streamedRunSendsImageGenerationToolToModel() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Done")),
        ])
        let imageGeneration = ImageGenerationTool(model: "gpt-image-1", size: .landscape)
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [.imageGeneration(imageGeneration)]
        )

        let stream = await Runner().runStreamed(agent, input: "Create image", context: ())
        _ = try await collect(stream)

        let requests = await model.requests
        #expect(requests.first?.tools == [.imageGeneration(imageGeneration)])
        #expect(requests.first?.include.isEmpty == true)
    }

    @Test
    func streamedRunEmitsHostedToolCallRunItemFromCompletedResponse() async throws {
        let hostedCall = HostedToolCall(
            id: "ig_123",
            type: "image_generation_call",
            status: "completed",
            result: "base64-result"
        )
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Done", hostedToolCalls: [hostedCall])),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let stream = await Runner().runStreamed(agent, input: "Create image", context: ())
        let events = try await collect(stream)

        #expect(runItemNames(in: events) == [.toolCalled, .messageOutputCreated])
        let runItems = events.compactMap { event -> RunItem? in
            guard case let .runItemStreamEvent(runItemEvent) = event else {
                return nil
            }
            return runItemEvent.item
        }
        #expect(runItems == [
            .hostedToolCall(HostedToolCallItem(
                agent: RunItemAgent(name: "test"),
                toolCall: hostedCall,
                responseID: "resp_1"
            )),
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "test"),
                text: "Done",
                responseID: "resp_1"
            )),
        ])
    }

    @Test
    func streamedRunEmitsMCPListToolsEventNameFromCompletedResponse() async throws {
        let hostedCall = HostedToolCall(
            id: "mcp_list_123",
            type: "mcp_list_tools",
            status: "completed",
            serverLabel: "docs"
        )
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Done", hostedToolCalls: [hostedCall])),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let stream = await Runner().runStreamed(agent, input: "List tools", context: ())
        let events = try await collect(stream)

        #expect(runItemNames(in: events) == [.mcpListTools, .messageOutputCreated])
        let runItems = events.compactMap { event -> RunItem? in
            guard case let .runItemStreamEvent(runItemEvent) = event else {
                return nil
            }
            return runItemEvent.item
        }
        #expect(runItems.first == .hostedToolCall(HostedToolCallItem(
            agent: RunItemAgent(name: "test"),
            toolCall: hostedCall,
            responseID: "resp_1"
        )))
    }

    @Test
    func streamedRunEmitsMCPApprovalRequestedEventNameFromCompletedResponse() async throws {
        let hostedCall = HostedToolCall(
            id: "mcp_approval_123",
            type: "mcp_approval_request",
            status: "pending",
            serverLabel: "docs",
            approvalRequestID: "approval_123",
            name: "search",
            arguments: #"{"query":"agents"}"#
        )
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Done", hostedToolCalls: [hostedCall])),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let stream = await Runner().runStreamed(agent, input: "Search docs", context: ())
        let events = try await collect(stream)

        #expect(runItemNames(in: events) == [.mcpApprovalRequested, .messageOutputCreated])
        let hostedToolCallItems = events.compactMap { event -> HostedToolCallItem? in
            guard
                case let .runItemStreamEvent(runItemEvent) = event,
                case let .hostedToolCall(item) = runItemEvent.item
            else {
                return nil
            }
            return item
        }
        #expect(hostedToolCallItems == [
            HostedToolCallItem(
                agent: RunItemAgent(name: "test"),
                toolCall: hostedCall,
                responseID: "resp_1"
            ),
        ])
        #expect(hostedToolCallItems.first?.toolCall.approvalRequestID == "approval_123")
        #expect(hostedToolCallItems.first?.toolCall.name == "search")
        #expect(hostedToolCallItems.first?.toolCall.arguments == #"{"query":"agents"}"#)
        #expect(hostedToolCallItems.first?.toolCall.serverLabel == "docs")
    }

    @Test
    func streamedRunEmitsToolCalledEventNameForMCPCallFromCompletedResponse() async throws {
        let hostedCall = HostedToolCall(
            id: "mcp_call_123",
            type: "mcp_call",
            status: "completed",
            serverLabel: "docs",
            name: "search",
            arguments: #"{"query":"agents"}"#,
            output: "result"
        )
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Done", hostedToolCalls: [hostedCall])),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let stream = await Runner().runStreamed(agent, input: "Search docs", context: ())
        let events = try await collect(stream)

        #expect(runItemNames(in: events) == [.toolCalled, .messageOutputCreated])
    }

    @Test
    func streamedToolLoopForwardsSameConversationIDOnEveryModelRequest() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            )),
        ])
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_2", outputText: "Done")),
        ])
        let tool = FunctionTool<Void>(name: "get_weather", parameters: objectSchema) { _, _ in
            "sunny"
        }
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])

        let stream = await Runner().runStreamed(agent, input: "Weather?", context: (), conversationID: "conv_123")
        _ = try await collect(stream)

        let requests = await model.requests
        #expect(requests.map(\.conversationID) == ["conv_123", "conv_123"])
    }

    @Test
    func streamedSessionAndConversationIDThrowsBeforeModelCall() async throws {
        let session = MemorySession()
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Unused")),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let stream = await Runner().runStreamed(
            agent,
            input: "Hello",
            context: (),
            conversationID: "conv_123",
            session: session
        )

        await #expect(throws: AgentError.invalidRunConfiguration(
            message: "Session and conversationID cannot be used together."
        )) {
            _ = try await collect(stream)
        }
        #expect(await model.requests.isEmpty)
    }

    @Test
    func streamedRunAggregatesCompletedResponseUsageOnly() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .raw(type: "usage.delta", data: "ignored"),
            .textDelta("Hel"),
            .completed(ModelResponse(
                responseID: "resp_1",
                outputText: "Hello",
                usage: Usage(requests: 1, inputTokens: 3, outputTokens: 4, totalTokens: 7)
            )),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let stream = await Runner().runStreamed(agent, input: "Hi", context: ())

        _ = try await collect(stream)

        let result = try #require(await stream.finalResult)
        #expect(result.usage == Usage(
            requests: 1,
            inputTokens: 3,
            outputTokens: 4,
            totalTokens: 7,
            requestUsageEntries: [
                RequestUsage(inputTokens: 3, outputTokens: 4, totalTokens: 7),
            ]
        ))
    }

    @Test
    func streamedRunPassesResolvedModelSettingsToStreamResponse() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Hello")),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            modelSettings: ModelSettings(
                temperature: 0.2,
                topP: 0.8,
                maxTokens: 128,
                parallelToolCalls: false,
                toolChoice: .auto,
                store: true
            )
        )
        let stream = await Runner().runStreamed(
            agent,
            input: "Hi",
            context: (),
            modelSettings: ModelSettings(topP: 0.95, toolChoice: .function(name: "lookup"))
        )

        _ = try await collect(stream)

        let requests = await model.requests
        #expect(requests.first?.modelSettings == ModelSettings(
            temperature: 0.2,
            topP: 0.95,
            maxTokens: 128,
            parallelToolCalls: false,
            toolChoice: .function(name: "lookup"),
            store: true
        ))
    }

    @Test
    func outputGuardrailTripwireThrowsDuringFinalization() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "blocked")),
        ])
        let guardrail = OutputGuardrail<Void, String>(name: "block") { _, _, _ in
            GuardrailFunctionOutput(tripwireTriggered: true)
        }
        let agent = TextAgent<Void>(name: "test", model: model, outputGuardrails: [guardrail])
        let stream = await Runner().runStreamed(agent, input: "Hi", context: ())

        do {
            _ = try await collect(stream)
            Issue.record("Expected output guardrail tripwire")
        } catch is OutputGuardrailTripwireTriggered<String> {
            #expect(await stream.finalResult == nil)
        }
    }

    @Test
    func streamedFunctionCallEmitsToolEventsThenFinalResponse() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            )),
        ])
        await model.enqueueStreamResponse([
            .textDelta("Done"),
            .completed(ModelResponse(responseID: "resp_2", outputText: "Done")),
        ])
        let tool = FunctionTool<Void>(name: "get_weather", parameters: objectSchema) { _, _ in
            "sunny"
        }
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])
        let stream = await Runner().runStreamed(agent, input: "Weather?", context: ())

        let events = try await collect(stream)

        #expect(runItemNames(in: events) == [.toolCalled, .toolOutput, .messageOutputCreated])
        let result = try #require(await stream.finalResult)
        #expect(result.finalOutput == "Done")
        #expect(result.newItems == [
            .toolCall(ToolCallItem(
                agent: RunItemAgent(name: "test"),
                callID: "call_1",
                name: "get_weather",
                arguments: "{}",
                responseID: "resp_1"
            )),
            .toolCallOutput(ToolCallOutputItem(agent: RunItemAgent(name: "test"), callID: "call_1", output: "sunny")),
            .messageOutput(MessageOutputItem(agent: RunItemAgent(name: "test"), text: "Done", responseID: "resp_2")),
        ])
    }

    @Test
    func streamedStopOnFirstToolEmitsToolEventsAndFinalResultOnly() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .textDelta("thinking"),
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")],
                usage: Usage(requests: 1, inputTokens: 2, outputTokens: 3, totalTokens: 5)
            )),
        ])
        let tool = FunctionTool<Void>(name: "get_weather", parameters: objectSchema) { _, _ in
            "sunny"
        }
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            functionTools: [tool]
        )
        let stream = await Runner().runStreamed(agent, input: "Weather?", context: (), maxTurns: 1)

        let events = try await collect(stream)

        #expect(runItemNames(in: events) == [.toolCalled, .toolOutput])
        #expect(events.contains { event in
            guard case .rawModelStreamEvent(.textDelta("thinking")) = event else {
                return false
            }
            return true
        })
        let result = try #require(await stream.finalResult)
        #expect(result.finalOutput == "sunny")
        #expect(result.lastResponseID == "resp_1")
        #expect(result.usage.requests == 1)
        #expect(result.newItems == [
            .toolCall(ToolCallItem(
                agent: RunItemAgent(name: "test"),
                callID: "call_1",
                name: "get_weather",
                arguments: "{}",
                responseID: "resp_1"
            )),
            .toolCallOutput(ToolCallOutputItem(agent: RunItemAgent(name: "test"), callID: "call_1", output: "sunny")),
        ])
        #expect(await model.streamResponseCount == 1)
    }

    @Test
    func streamedToolLoopAggregatesCompletedResponsesOnceEach() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")],
                usage: Usage(requests: 1, inputTokens: 2, outputTokens: 3, totalTokens: 5)
            )),
        ])
        await model.enqueueStreamResponse([
            .textDelta("Done"),
            .completed(ModelResponse(
                responseID: "resp_2",
                outputText: "Done",
                usage: Usage(requests: 1, inputTokens: 7, outputTokens: 11, totalTokens: 18)
            )),
        ])
        let tool = FunctionTool<Void>(name: "get_weather", parameters: objectSchema) { _, _ in
            "sunny"
        }
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])
        let stream = await Runner().runStreamed(agent, input: "Weather?", context: ())

        _ = try await collect(stream)

        let result = try #require(await stream.finalResult)
        #expect(result.usage.requests == 2)
        #expect(result.usage.inputTokens == 9)
        #expect(result.usage.outputTokens == 14)
        #expect(result.usage.totalTokens == 23)
        #expect(result.usage.requestUsageEntries == [
            RequestUsage(inputTokens: 2, outputTokens: 3, totalTokens: 5),
            RequestUsage(inputTokens: 7, outputTokens: 11, totalTokens: 18),
        ])
    }

    @Test
    func streamedFunctionToolUseResetsLaterToolChoice() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            )),
        ])
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_2", outputText: "Done")),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            modelSettings: ModelSettings(toolChoice: .required),
            functionTools: [
                FunctionTool<Void>(name: "get_weather", parameters: objectSchema) { _, _ in
                    "sunny"
                },
            ]
        )
        let stream = await Runner().runStreamed(agent, input: "Weather?", context: ())

        _ = try await collect(stream)

        let requests = await model.requests
        #expect(requests.map(\.modelSettings.toolChoice) == [.required, nil])
    }

    @Test
    func streamedAndNonStreamedRunsProduceEquivalentInputLists() async throws {
        let streamedModel = FakeModel()
        await streamedModel.enqueueStreamResponse([
            .completed(ModelResponse(
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            )),
        ])
        await streamedModel.enqueueStreamResponse([
            .completed(ModelResponse(outputText: "Done")),
        ])
        let nonStreamedModel = FakeModel(responses: [
            ModelResponse(
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(outputText: "Done"),
        ])
        let tool = FunctionTool<Void>(name: "get_weather", parameters: objectSchema) { _, _ in
            "sunny"
        }
        let streamedAgent = TextAgent<Void>(name: "test", model: streamedModel, functionTools: [tool])
        let nonStreamedAgent = TextAgent<Void>(name: "test", model: nonStreamedModel, functionTools: [tool])
        let runner = Runner()

        let stream = await runner.runStreamed(streamedAgent, input: "Weather?", context: ())
        _ = try await collect(stream)
        let streamedResult = try #require(await stream.finalResult)
        let nonStreamedResult = try await runner.run(nonStreamedAgent, input: "Weather?", context: ())

        #expect(streamedResult.toInputList() == nonStreamedResult.toInputList())
        let streamedRequests = await streamedModel.requests
        let nonStreamedRequests = await nonStreamedModel.requests
        #expect(streamedRequests[1].input == nonStreamedRequests[1].input)
        #expect(streamedRequests[1].previousResponseID == nil)
    }

    @Test
    func streamedHandoffEmitsHandoffEventsAgentUpdateThenTargetFinalResponse() async throws {
        let sourceModel = FakeModel()
        await sourceModel.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            )),
        ])
        let targetModel = FakeModel()
        await targetModel.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_2", outputText: "Target answer")),
        ])
        let target = TextAgent<Void>(name: "Target", model: targetModel)
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            handoffs: [Handoff(agent: target)]
        )
        let stream = await Runner().runStreamed(source, input: "Transfer", context: ())

        let events = try await collect(stream)

        #expect(runItemNames(in: events) == [.handoffRequested, .handoffOccurred, .messageOutputCreated])
        #expect(agentUpdateNames(in: events) == ["Target"])
        let result = try #require(await stream.finalResult)
        #expect(result.lastAgent.name == "Target")
        #expect(result.finalOutput == "Target answer")
    }

    @Test
    func streamedHandoffMarksSourceAgentToolChoiceForLaterResetInSameRun() async throws {
        let sourceModel = FakeModel()
        await sourceModel.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            )),
        ])
        await sourceModel.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_3", outputText: "Source answer")),
        ])
        let targetModel = FakeModel()
        await targetModel.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_2",
                functionCalls: [FunctionCall(callID: "call_2", name: "transfer_to_source", arguments: "{}")]
            )),
        ])
        let sourceBox = AgentBox<Void, String>()
        let target = TextAgent<Void>(
            name: "Source",
            model: targetModel,
            handoffs: [
                Handoff(
                    toolName: "transfer_to_source",
                    toolDescription: "Transfer to source.",
                    agentName: "Source",
                    isEnabled: { _, _ in true }
                ) { _, _ in
                    try await sourceBox.agent()
                },
            ]
        )
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            handoffs: [Handoff(agent: target, toolName: "transfer_to_target")]
        )
        await sourceBox.set(source)
        let stream = await Runner().runStreamed(
            source,
            input: "Transfer",
            context: (),
            modelSettings: ModelSettings(toolChoice: .required)
        )

        _ = try await collect(stream)

        let sourceRequests = await sourceModel.requests
        #expect(sourceRequests.map(\.modelSettings.toolChoice) == [.required, nil])
        let targetRequests = await targetModel.requests
        #expect(targetRequests.map(\.modelSettings.toolChoice) == [.required])
    }

    @Test
    func maxTurnsThrowsWhenStreamedFunctionCallRequiresAnotherTurn() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            )),
        ])
        let tool = FunctionTool<Void>(name: "get_weather", parameters: objectSchema) { _, _ in
            "unused"
        }
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])
        let stream = await Runner().runStreamed(agent, input: "Weather?", context: (), maxTurns: 1)

        await #expect(throws: AgentError.maxTurnsExceeded) {
            _ = try await collect(stream)
        }
    }

    @Test
    func structuredOutputParsesFromCompletedStreamedResponse() async throws {
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: #"{"answer":"42"}"#)),
        ])
        let agent = Agent<Void, Answer>(
            name: "test",
            model: model,
            outputSchema: answerOutputSchema
        )
        let stream = await Runner().runStreamed(agent, input: "Answer?", context: ())

        _ = try await collect(stream)

        let result = try #require(await stream.finalResult)
        #expect(result.finalOutput == Answer(answer: "42"))
    }

    @Test
    func successfulStreamedRunPersistsSessionItems() async throws {
        let session = MemorySession()
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Hello")),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let stream = await Runner().runStreamed(agent, input: "Hi", context: (), session: session)

        _ = try await collect(stream)

        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "Hi"),
            .message(role: "assistant", content: "Hello"),
        ])
    }

    @Test
    func streamedStopOnFirstToolPersistsToolFinalHistoryOnceWithoutAssistantMessage() async throws {
        let session = MemorySession()
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            )),
        ])
        let tool = FunctionTool<Void>(name: "get_weather", parameters: objectSchema) { _, _ in
            "sunny"
        }
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            functionTools: [tool]
        )
        let stream = await Runner().runStreamed(agent, input: "Weather?", context: (), session: session)

        _ = try await collect(stream)

        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "Weather?"),
            .functionCall(callID: "call_1", name: "get_weather", arguments: "{}"),
            .functionCallOutput(callID: "call_1", output: "sunny"),
        ])
    }

    @Test
    func streamedOutputGuardrailTripwirePersistsNothing() async throws {
        let session = MemorySession()
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "blocked")),
        ])
        let guardrail = OutputGuardrail<Void, String>(name: "block") { _, _, _ in
            GuardrailFunctionOutput(tripwireTriggered: true)
        }
        let agent = TextAgent<Void>(name: "test", model: model, outputGuardrails: [guardrail])
        let stream = await Runner().runStreamed(agent, input: "Hi", context: (), session: session)

        do {
            _ = try await collect(stream)
            Issue.record("Expected output guardrail tripwire")
        } catch is OutputGuardrailTripwireTriggered<String> {}

        #expect(try await session.getItems(limit: nil).isEmpty)
    }

    @Test
    func streamedInputGuardrailTripwirePersistsCurrentInputOnly() async throws {
        let session = MemorySession()
        let model = FakeModel()
        let guardrail = InputGuardrail<Void, String>(name: "block") { _, _, _ in
            GuardrailFunctionOutput(tripwireTriggered: true)
        }
        let agent = TextAgent<Void>(name: "test", model: model, inputGuardrails: [guardrail])
        let stream = await Runner().runStreamed(agent, input: "Hi", context: (), session: session)

        do {
            _ = try await collect(stream)
            Issue.record("Expected input guardrail tripwire")
        } catch is InputGuardrailTripwireTriggered {}

        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "Hi"),
        ])
    }

    @Test
    func unconsumedStreamPersistsNothing() async throws {
        let session = MemorySession()
        let model = FakeModel()
        await model.enqueueStreamResponse([
            .completed(ModelResponse(responseID: "resp_1", outputText: "Hello")),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        _ = await Runner().runStreamed(agent, input: "Hi", context: (), session: session)

        #expect(try await session.getItems(limit: nil).isEmpty)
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

    private func textDeltas<Context: Sendable, Output: Sendable>(
        in events: [RunStreamEvent<Context, Output>]
    ) -> [String] {
        events.compactMap { event in
            guard case let .rawModelStreamEvent(.textDelta(delta)) = event else {
                return nil
            }
            return delta
        }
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

    private func agentUpdateNames<Context: Sendable, Output: Sendable>(
        in events: [RunStreamEvent<Context, Output>]
    ) -> [String] {
        events.compactMap { event in
            guard case let .agentUpdatedStreamEvent(agent) = event else {
                return nil
            }
            return agent.name
        }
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
}

private struct Answer: Decodable, Equatable, Sendable {
    let answer: String
}

private actor AgentBox<Context: Sendable, Output: Sendable> {
    private var storedAgent: Agent<Context, Output>?

    func set(_ agent: Agent<Context, Output>) {
        storedAgent = agent
    }

    func agent() throws -> Agent<Context, Output> {
        guard let storedAgent else {
            throw MissingAgentError()
        }
        return storedAgent
    }
}

private struct MissingAgentError: Error {}

private actor StreamInstructionRecorder {
    private(set) var values: [String] = []

    func append(_ value: String) {
        values.append(value)
    }
}

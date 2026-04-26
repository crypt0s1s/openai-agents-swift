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
        #expect(result.modelInput == .text("Hello"))
        #expect(result.toInputList() == [
            .message(role: "user", content: "Hello"),
            .message(role: "assistant", content: "Hello there"),
        ])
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
    func contentInputNormalizesToUserContentMessage() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let input: [ModelInputContent] = [
            .text("Describe this."),
            .image(ModelInputImage(imageURL: "https://example.com/image.png", detail: .high)),
            .file(ModelInputFile(fileID: "file_123", filename: "doc.pdf")),
        ]

        let result = try await Runner().run(agent, input: input, context: ())

        let expectedInput: ModelInput = .items([.contentMessage(role: "user", content: input)])
        #expect(result.input == nil)
        #expect(result.modelInput == expectedInput)
        #expect(result.toInputList().first == .contentMessage(role: "user", content: input))
        let requests = await model.requests
        #expect(requests.first?.input == expectedInput)
    }

    @Test
    func staticInstructionsRemainReadableAndReachModelRequest() async throws {
        let model = FakeModel(responses: [
            ModelResponse(outputText: "Hello"),
        ])
        let agent = TextAgent<Void>(name: "test", instructions: "Static instructions.", model: model)

        #expect(agent.instructions == "Static instructions.")

        _ = try await Runner().run(agent, input: "Hi", context: ())

        let requests = await model.requests
        #expect(requests.first?.systemInstructions == "Static instructions.")
    }

    @Test
    func runForwardsConversationIDIntoModelRequest() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Hello"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        _ = try await Runner().run(agent, input: "Hi", context: (), conversationID: "conv_123")

        let requests = await model.requests
        #expect(requests.first?.conversationID == "conv_123")
    }

    @Test
    func runToolLoopForwardsSameConversationIDOnEveryModelRequest() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [weatherTool(output: "sunny")])

        _ = try await Runner().run(agent, input: "Weather?", context: (), conversationID: "conv_123")

        let requests = await model.requests
        #expect(requests.map(\.conversationID) == ["conv_123", "conv_123"])
    }

    @Test
    func runAcceptsConversationIDWithPreviousResponseIDInModelRequest() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Hello"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        _ = try await Runner().run(
            agent,
            input: "Hi",
            context: (),
            previousResponseID: "resp_previous",
            conversationID: "conv_123"
        )

        let request = try #require(await model.requests.first)
        #expect(request.previousResponseID == "resp_previous")
        #expect(request.conversationID == "conv_123")
    }

    @Test
    func dynamicInstructionsReceiveCurrentContextAndAgent() async throws {
        let model = FakeModel(responses: [
            ModelResponse(outputText: "Hello"),
        ])
        let recorder = InstructionRecorder()
        let agent = TextAgent<String>(
            name: "dynamic",
            dynamicInstructions: { context, agent in
                await recorder.append("\(context.context):\(agent.name)")
                return "Context \(context.context) for \(agent.name)"
            },
            model: model
        )

        _ = try await Runner().run(agent, input: "Hi", context: "ctx")

        #expect(await recorder.values == ["ctx:dynamic"])
        let requests = await model.requests
        #expect(requests.first?.systemInstructions == "Context ctx for dynamic")
    }

    @Test
    func dynamicInstructionsResolveOncePerModelTurnAfterToolOutput() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let recorder = InstructionRecorder()
        let agent = TextAgent<Void>(
            name: "test",
            dynamicInstructions: { _, agent in
                let count = await recorder.count + 1
                let instruction = "\(agent.name) turn \(count)"
                await recorder.append(instruction)
                return instruction
            },
            model: model,
            functionTools: [weatherTool(output: "sunny")]
        )

        _ = try await Runner().run(agent, input: "Weather?", context: ())

        #expect(await recorder.values == ["test turn 1", "test turn 2"])
        let requests = await model.requests
        #expect(requests.map(\.systemInstructions) == ["test turn 1", "test turn 2"])
    }

    @Test
    func staticPromptReachesModelRequestWithInstructions() async throws {
        let model = FakeModel(responses: [
            ModelResponse(outputText: "Hello"),
        ])
        let prompt = Prompt(id: "pmpt_static", version: "1", variables: ["city": .string("Sydney")])
        let agent = TextAgent<Void>(
            name: "test",
            instructions: "Be brief.",
            prompt: prompt,
            model: model
        )

        _ = try await Runner().run(agent, input: "Hi", context: ())

        let request = try #require(await model.requests.first)
        #expect(request.systemInstructions == "Be brief.")
        #expect(request.prompt == prompt)
    }

    @Test
    func dynamicPromptReceivesCurrentContextAndAgent() async throws {
        let model = FakeModel(responses: [
            ModelResponse(outputText: "Hello"),
        ])
        let recorder = InstructionRecorder()
        let agent = TextAgent<String>(
            name: "dynamic",
            dynamicPrompt: { context, agent in
                await recorder.append("\(context.context):\(agent.name)")
                return Prompt(id: "pmpt_dynamic", variables: ["value": .string(context.context)])
            },
            model: model
        )

        _ = try await Runner().run(agent, input: "Hi", context: "ctx")

        #expect(await recorder.values == ["ctx:dynamic"])
        let request = try #require(await model.requests.first)
        #expect(request.prompt == Prompt(id: "pmpt_dynamic", variables: ["value": .string("ctx")]))
    }

    @Test
    func dynamicPromptResolvesOncePerModelTurnAfterToolOutput() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let recorder = InstructionRecorder()
        let agent = TextAgent<Void>(
            name: "test",
            dynamicPrompt: { _, agent in
                let count = await recorder.count + 1
                await recorder.append("\(agent.name) turn \(count)")
                return Prompt(id: "pmpt_dynamic", variables: ["turn": .string("\(count)")])
            },
            model: model,
            functionTools: [weatherTool(output: "sunny")]
        )

        _ = try await Runner().run(agent, input: "Weather?", context: ())

        #expect(await recorder.values == ["test turn 1", "test turn 2"])
        let requests = await model.requests
        #expect(requests.map(\.prompt) == [
            Prompt(id: "pmpt_dynamic", variables: ["turn": .string("1")]),
            Prompt(id: "pmpt_dynamic", variables: ["turn": .string("2")]),
        ])
    }

    @Test
    func handoffTargetTurnResolvesTargetDynamicInstructions() async throws {
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            ),
        ])
        let targetModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let recorder = InstructionRecorder()
        let target = TextAgent<Void>(
            name: "Target",
            dynamicInstructions: { _, agent in
                await recorder.append(agent.name)
                return "Target dynamic instructions."
            },
            model: targetModel
        )
        let source = TextAgent<Void>(
            name: "Source",
            dynamicInstructions: { _, agent in
                await recorder.append(agent.name)
                return "Source dynamic instructions."
            },
            model: sourceModel,
            handoffs: [Handoff(agent: target)]
        )

        _ = try await Runner().run(source, input: "Transfer", context: ())

        #expect(await recorder.values == ["Source", "Target"])
        let sourceRequests = await sourceModel.requests
        let targetRequests = await targetModel.requests
        #expect(sourceRequests.first?.systemInstructions == "Source dynamic instructions.")
        #expect(targetRequests.first?.systemInstructions == "Target dynamic instructions.")
    }

    @Test
    func throwingDynamicInstructionsPreventLLMStartAndModelInvocation() async throws {
        let model = FakeModel(responses: [
            ModelResponse(outputText: "unused"),
        ])
        let recorder = InstructionRecorder()
        let hooks = RunHooks<Void, String>(
            onLLMStart: { _, _, _ in await recorder.append("llmStart") }
        )
        let agent = TextAgent<Void>(
            name: "test",
            dynamicInstructions: { _, _ in throw DynamicInstructionError() },
            model: model
        )

        await #expect(throws: DynamicInstructionError.self) {
            _ = try await Runner().run(agent, input: "Hi", context: (), hooks: hooks)
        }

        #expect(await model.responseCount == 0)
        #expect(await recorder.values.isEmpty)
    }

    @Test
    func throwingDynamicPromptPreventsLLMStartAndModelInvocation() async throws {
        let model = FakeModel(responses: [
            ModelResponse(outputText: "unused"),
        ])
        let recorder = InstructionRecorder()
        let hooks = RunHooks<Void, String>(
            onLLMStart: { _, _, _ in await recorder.append("llmStart") }
        )
        let agent = TextAgent<Void>(
            name: "test",
            dynamicPrompt: { _, _ in throw DynamicInstructionError() },
            model: model
        )

        await #expect(throws: DynamicInstructionError.self) {
            _ = try await Runner().run(agent, input: "Hi", context: (), hooks: hooks)
        }

        #expect(await model.responseCount == 0)
        #expect(await recorder.values.isEmpty)
    }

    @Test
    func llmStartHookSeesResolvedDynamicInstructions() async throws {
        let model = FakeModel(responses: [
            ModelResponse(outputText: "Hello"),
        ])
        let recorder = InstructionRecorder()
        let hooks = RunHooks<Void, String>(
            onLLMStart: { _, _, request in
                await recorder.append(request.systemInstructions ?? "nil")
            }
        )
        let agent = TextAgent<Void>(
            name: "test",
            dynamicInstructions: { _, _ in "Resolved instructions." },
            model: model
        )

        _ = try await Runner().run(agent, input: "Hi", context: (), hooks: hooks)

        #expect(await recorder.values == ["Resolved instructions."])
    }

    @Test
    func llmStartHookSeesResolvedDynamicPrompt() async throws {
        let model = FakeModel(responses: [
            ModelResponse(outputText: "Hello"),
        ])
        let recorder = InstructionRecorder()
        let hooks = RunHooks<Void, String>(
            onLLMStart: { _, _, request in
                await recorder.append(request.prompt?.id ?? "nil")
            }
        )
        let agent = TextAgent<Void>(
            name: "test",
            dynamicPrompt: { _, _ in Prompt(id: "pmpt_resolved") },
            model: model
        )

        _ = try await Runner().run(agent, input: "Hi", context: (), hooks: hooks)

        #expect(await recorder.values == ["pmpt_resolved"])
    }

    @Test
    func runAggregatesSingleResponseUsage() async throws {
        let usage = Usage(requests: 1, inputTokens: 3, outputTokens: 4, totalTokens: 7)
        let expectedUsage = Usage(
            requests: 1,
            inputTokens: 3,
            outputTokens: 4,
            totalTokens: 7,
            requestUsageEntries: [
                RequestUsage(inputTokens: 3, outputTokens: 4, totalTokens: 7),
            ]
        )
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Hello", usage: usage),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let result = try await Runner().run(agent, input: "Hi", context: ())

        #expect(result.usage == expectedUsage)
        #expect(result.contextWrapper.usage == expectedUsage)
    }

    @Test
    func runAggregatesToolLoopUsageAndToolCanReadPriorUsage() async throws {
        let recorder = UsageRecorder()
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "read_usage", arguments: "{}")],
                usage: Usage(requests: 1, inputTokens: 2, outputTokens: 3, totalTokens: 5)
            ),
            ModelResponse(
                responseID: "resp_2",
                outputText: "Done",
                usage: Usage(requests: 1, inputTokens: 7, outputTokens: 11, totalTokens: 18)
            ),
        ])
        let tool = FunctionTool<Void>(name: "read_usage", parameters: objectSchema) { context, _ in
            await recorder.record(context.usage)
            return "ok"
        }
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])

        let result = try await Runner().run(agent, input: "Use tool", context: ())

        #expect(await recorder.values == [
            Usage(
                requests: 1,
                inputTokens: 2,
                outputTokens: 3,
                totalTokens: 5,
                requestUsageEntries: [
                    RequestUsage(inputTokens: 2, outputTokens: 3, totalTokens: 5),
                ]
            ),
        ])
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
    func runWithMissingUsageStaysZero() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Hello"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let result = try await Runner().run(agent, input: "Hi", context: ())

        #expect(result.usage == Usage())
    }

    @Test
    func itemInputOverloadSendsItemsToModelAndClearsCompatibilityInput() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Continued"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let input: [ModelInputItem] = [
            .message(role: "user", content: "Hello"),
            .message(role: "assistant", content: "Hi"),
        ]
        let runner = Runner()

        let result = try await runner.run(agent, input: input, context: ())

        #expect(result.input == nil)
        #expect(result.modelInput == .items(input))
        #expect(result.toInputList() == input + [
            .message(role: "assistant", content: "Continued"),
        ])
        let requests = await model.requests
        #expect(requests.first?.input == .items(input))
    }

    @Test
    func runnerSendsEnabledToolDefinitionsToModel() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            functionTools: [weatherTool()]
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
    func runnerSendsFileSearchToolAndRequestedIncludeToModel() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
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

        _ = try await Runner().run(agent, input: "Search docs", context: ())

        let requests = await model.requests
        #expect(requests.first?.tools == [.fileSearch(fileSearch)])
        #expect(requests.first?.include == [.fileSearchResults])
    }

    @Test
    func runnerOmitsFileSearchIncludeWhenResultsAreNotRequested() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [.fileSearch(FileSearchTool(vectorStoreIDs: ["vs_123"]))]
        )

        _ = try await Runner().run(agent, input: "Search docs", context: ())

        let requests = await model.requests
        #expect(requests.first?.include.isEmpty == true)
    }

    @Test
    func runnerSendsWebSearchToolAndRequestedIncludeToModel() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let webSearch = WebSearchTool(searchContextSize: .high, includeSources: true)
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [.webSearch(webSearch)]
        )

        _ = try await Runner().run(agent, input: "Search web", context: ())

        let requests = await model.requests
        #expect(requests.first?.tools == [.webSearch(webSearch)])
        #expect(requests.first?.include == [.webSearchActionSources])
    }

    @Test
    func runnerSendsCodeInterpreterToolToModel() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let codeInterpreter = CodeInterpreterTool(container: .auto(
            fileIDs: ["file_123"],
            memoryLimit: .fourGB
        ))
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [.codeInterpreter(codeInterpreter)]
        )

        _ = try await Runner().run(agent, input: "Run code", context: ())

        let requests = await model.requests
        #expect(requests.first?.tools == [.codeInterpreter(codeInterpreter)])
        #expect(requests.first?.include.isEmpty == true)
    }

    @Test
    func runnerSendsImageGenerationToolToModel() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let imageGeneration = ImageGenerationTool(
            model: "gpt-image-1",
            action: .edit,
            size: .square,
            quality: .high,
            inputFidelity: .high,
            inputImageMask: ImageGenerationInputImageMask(
                fileID: "file_mask",
                imageURL: "https://example.com/mask.png"
            ),
            outputFormat: .webp,
            background: .transparent,
            moderation: .low,
            outputCompression: 80,
            partialImages: 3
        )
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [.imageGeneration(imageGeneration)]
        )

        _ = try await Runner().run(agent, input: "Create image", context: ())

        let requests = await model.requests
        #expect(requests.first?.tools == [.imageGeneration(imageGeneration)])
        #expect(requests.first?.include.isEmpty == true)
    }

    @Test
    func runnerOmitsWebSearchIncludeWhenSourcesAreNotRequested() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [.webSearch(WebSearchTool())]
        )

        _ = try await Runner().run(agent, input: "Search web", context: ())

        let requests = await model.requests
        #expect(requests.first?.include.isEmpty == true)
    }

    @Test
    func disabledFunctionToolsAreFilteredWhileHostedToolsRemainInRequest() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let disabledTool = FunctionTool<Void>(
            name: "disabled",
            parameters: objectSchema,
            isEnabled: false
        ) { _, _ in
            Issue.record("Disabled function tool should not be invoked.")
            return "unexpected"
        }
        let fileSearch = FileSearchTool(vectorStoreIDs: ["vs_123"])
        let webSearch = WebSearchTool()
        let codeInterpreter = CodeInterpreterTool(container: .id("cntr_123"))
        let imageGeneration = ImageGenerationTool(model: "gpt-image-1")
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            tools: [
                .function(disabledTool),
                .fileSearch(fileSearch),
                .webSearch(webSearch),
                .codeInterpreter(codeInterpreter),
                .imageGeneration(imageGeneration),
            ]
        )

        _ = try await Runner().run(agent, input: "Search docs", context: ())

        let requests = await model.requests
        #expect(requests.first?.tools == [
            .fileSearch(fileSearch),
            .webSearch(webSearch),
            .codeInterpreter(codeInterpreter),
            .imageGeneration(imageGeneration),
        ])
    }

    @Test
    func runnerSurfacesHostedToolCallItemsBeforeMessageOutput() async throws {
        let hostedCall = HostedToolCall(
            id: "mcp_123",
            type: "mcp_call",
            status: "completed",
            serverLabel: "deepwiki",
            name: "search",
            arguments: #"{"query":"agents"}"#,
            output: "metadata"
        )
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done", hostedToolCalls: [hostedCall]),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let result = try await Runner().run(agent, input: "Create image", context: ())

        #expect(result.finalOutput == "Done")
        #expect(result.newItems == [
            .hostedToolCall(HostedToolCallItem(
                agent: RunItemAgent(name: "test"),
                toolCall: hostedCall,
                responseID: "resp_123"
            )),
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "test"),
                text: "Done",
                responseID: "resp_123"
            )),
        ])
    }

    @Test
    func toInputListOmitsHostedToolCallItems() async throws {
        let hostedCall = HostedToolCall(
            id: "ig_123",
            type: "image_generation_call",
            status: "completed",
            result: "base64-result"
        )
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done", hostedToolCalls: [hostedCall]),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        let result = try await Runner().run(agent, input: "Create image", context: ())

        #expect(result.toInputList() == [
            .message(role: "user", content: "Create image"),
            .message(role: "assistant", content: "Done"),
        ])
    }

    @Test
    func fileSearchDoesNotTriggerFunctionToolUseBehaviorOrGuardrails() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            tools: [.fileSearch(FileSearchTool(vectorStoreIDs: ["vs_123"]))]
        )

        let result = try await Runner().run(agent, input: "Search docs", context: ())

        #expect(result.finalOutput == "Done")
        #expect(result.toolInputGuardrailResults.isEmpty)
        #expect(result.toolOutputGuardrailResults.isEmpty)
        #expect(result.newItems == [
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "test"),
                text: "Done",
                responseID: "resp_123"
            )),
        ])
    }

    @Test
    func webSearchDoesNotTriggerFunctionToolUseBehaviorOrGuardrails() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            tools: [.webSearch(WebSearchTool())]
        )

        let result = try await Runner().run(agent, input: "Search web", context: ())

        #expect(result.finalOutput == "Done")
        #expect(result.toolInputGuardrailResults.isEmpty)
        #expect(result.toolOutputGuardrailResults.isEmpty)
        #expect(result.newItems == [
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "test"),
                text: "Done",
                responseID: "resp_123"
            )),
        ])
    }

    @Test
    func codeInterpreterDoesNotTriggerFunctionToolUseBehaviorOrGuardrails() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            tools: [.codeInterpreter(CodeInterpreterTool())]
        )

        let result = try await Runner().run(agent, input: "Run code", context: ())

        #expect(result.finalOutput == "Done")
        #expect(result.toolInputGuardrailResults.isEmpty)
        #expect(result.toolOutputGuardrailResults.isEmpty)
        #expect(result.newItems == [
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "test"),
                text: "Done",
                responseID: "resp_123"
            )),
        ])
    }

    @Test
    func agentModelSettingsArePassedToModelRequest() async throws {
        let settings = ModelSettings(
            temperature: 0.2,
            topP: 0.9,
            maxTokens: 128,
            parallelToolCalls: true,
            toolChoice: .function(name: "get_weather"),
            store: false,
            truncation: .auto,
            reasoning: ModelReasoning(effort: .minimal, summary: .concise),
            verbosity: .low,
            metadata: ["agent": "test"],
            maxToolCalls: 4
        )
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model, modelSettings: settings)
        let runner = Runner()

        _ = try await runner.run(agent, input: "Hello", context: ())

        let requests = await model.requests
        #expect(requests.first?.modelSettings == settings)
    }

    @Test
    func agentHostedToolChoiceIsPassedToModelRequest() async throws {
        let settings = ModelSettings(toolChoice: .hosted(.fileSearch))
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model, modelSettings: settings)

        _ = try await Runner().run(agent, input: "Hello", context: ())

        let requests = await model.requests
        #expect(requests.first?.modelSettings.toolChoice == .hosted(.fileSearch))
    }

    @Test
    func runLevelModelSettingsOverrideNonNilFieldsAndInheritNilFields() async throws {
        let agentSettings = ModelSettings(
            temperature: 0.2,
            topP: 0.8,
            maxTokens: 128,
            parallelToolCalls: false,
            toolChoice: .auto,
            store: true,
            truncation: .disabled,
            reasoning: ModelReasoning(effort: .low, summary: .auto),
            verbosity: .medium,
            metadata: ["agent": "base"],
            maxToolCalls: 2
        )
        let runSettings = ModelSettings(
            temperature: 0.7,
            maxTokens: 256,
            toolChoice: .required,
            truncation: .auto,
            reasoning: ModelReasoning(effort: .high, summary: .detailed),
            verbosity: .high,
            metadata: ["run": "override"],
            maxToolCalls: 5
        )
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model, modelSettings: agentSettings)
        let runner = Runner()

        _ = try await runner.run(agent, input: "Hello", context: (), modelSettings: runSettings)

        let requests = await model.requests
        #expect(requests.first?.modelSettings == ModelSettings(
            temperature: 0.7,
            topP: 0.8,
            maxTokens: 256,
            parallelToolCalls: false,
            toolChoice: .required,
            store: true,
            truncation: .auto,
            reasoning: ModelReasoning(effort: .high, summary: .detailed),
            verbosity: .high,
            metadata: ["run": "override"],
            maxToolCalls: 5
        ))
    }

    @Test
    func runLevelHostedToolChoiceOverridesAgentModelSettings() async throws {
        let agentSettings = ModelSettings(temperature: 0.2, toolChoice: .auto)
        let runSettings = ModelSettings(toolChoice: .hosted(.webSearch))
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model, modelSettings: agentSettings)

        _ = try await Runner().run(agent, input: "Hello", context: (), modelSettings: runSettings)

        let requests = await model.requests
        #expect(requests.first?.modelSettings == ModelSettings(
            temperature: 0.2,
            toolChoice: .hosted(.webSearch)
        ))
    }

    @Test
    func agentResetToolChoiceDefaultsToTrueAndCanBeDisabled() {
        let model = FakeModel()
        let defaultAgent = TextAgent<Void>(name: "default", model: model)
        let explicitAgent = TextAgent<Void>(name: "explicit", model: model, resetToolChoice: false)

        #expect(defaultAgent.resetToolChoice)
        #expect(!explicitAgent.resetToolChoice)
    }

    @Test
    func requiredToolChoiceResetsAfterFunctionToolUse() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            modelSettings: ModelSettings(toolChoice: .required),
            functionTools: [weatherTool(output: "sunny")]
        )

        _ = try await Runner().run(agent, input: "Weather?", context: ())

        let requests = await model.requests
        #expect(requests.map(\.modelSettings.toolChoice) == [.required, nil])
    }

    @Test
    func functionToolChoiceResetsAfterFunctionToolUse() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            modelSettings: ModelSettings(toolChoice: .function(name: "get_weather")),
            functionTools: [weatherTool(output: "sunny")]
        )

        _ = try await Runner().run(agent, input: "Weather?", context: ())

        let requests = await model.requests
        #expect(requests.map(\.modelSettings.toolChoice) == [.function(name: "get_weather"), nil])
    }

    @Test
    func hostedToolChoiceResetsAfterFunctionToolUse() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            modelSettings: ModelSettings(toolChoice: .hosted(.fileSearch)),
            functionTools: [weatherTool(output: "sunny")]
        )

        _ = try await Runner().run(agent, input: "Weather?", context: ())

        let requests = await model.requests
        #expect(requests.map(\.modelSettings.toolChoice) == [.hosted(.fileSearch), nil])
    }

    @Test
    func disabledResetToolChoicePreservesToolChoiceAfterFunctionToolUse() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            modelSettings: ModelSettings(toolChoice: .required),
            resetToolChoice: false,
            functionTools: [weatherTool(output: "sunny")]
        )

        _ = try await Runner().run(agent, input: "Weather?", context: ())

        let requests = await model.requests
        #expect(requests.map(\.modelSettings.toolChoice) == [.required, .required])
    }

    @Test
    func disabledResetToolChoicePreservesHostedToolChoiceAfterFunctionToolUse() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            modelSettings: ModelSettings(toolChoice: .hosted(.codeInterpreter)),
            resetToolChoice: false,
            functionTools: [weatherTool(output: "sunny")]
        )

        _ = try await Runner().run(agent, input: "Weather?", context: ())

        let requests = await model.requests
        #expect(requests.map(\.modelSettings.toolChoice) == [.hosted(.codeInterpreter), .hosted(.codeInterpreter)])
    }

    @Test
    func noneToolChoiceIsPreservedAfterFunctionToolUse() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            modelSettings: ModelSettings(toolChoice: ModelToolChoice.none),
            functionTools: [weatherTool(output: "sunny")]
        )

        _ = try await Runner().run(agent, input: "Weather?", context: ())

        let requests = await model.requests
        #expect(requests.map(\.modelSettings.toolChoice) == [ModelToolChoice.none, ModelToolChoice.none])
    }

    @Test
    func autoToolChoiceResetsAfterFunctionToolUse() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            modelSettings: ModelSettings(toolChoice: .auto),
            functionTools: [weatherTool(output: "sunny")]
        )

        _ = try await Runner().run(agent, input: "Weather?", context: ())

        let requests = await model.requests
        #expect(requests.map(\.modelSettings.toolChoice) == [.auto, nil])
    }

    @Test
    func runLevelToolChoiceResetsAfterFunctionToolUse() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            functionTools: [weatherTool(output: "sunny")]
        )
        let runSettings = ModelSettings(temperature: 0.4, toolChoice: .required)

        _ = try await Runner().run(agent, input: "Weather?", context: (), modelSettings: runSettings)

        let requests = await model.requests
        #expect(requests.map(\.modelSettings) == [
            ModelSettings(temperature: 0.4, toolChoice: .required),
            ModelSettings(temperature: 0.4),
        ])
        #expect(runSettings.toolChoice == .required)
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
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [weatherTool(output: "sunny")])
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
    func secondRunCanUseFirstRunInputList() async throws {
        let firstModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "First answer"),
        ])
        let secondModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_2", outputText: "Second answer"),
        ])
        let firstAgent = TextAgent<Void>(name: "first", model: firstModel)
        let secondAgent = TextAgent<Void>(name: "second", model: secondModel)
        let runner = Runner()

        let first = try await runner.run(firstAgent, input: "Hello", context: ())
        _ = try await runner.run(secondAgent, input: first.toInputList(), context: ())

        let requests = await secondModel.requests
        #expect(requests.first?.input == .items([
            .message(role: "user", content: "Hello"),
            .message(role: "assistant", content: "First answer"),
        ]))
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
            functionTools: [weatherTool(output: "sunny")],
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
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [first, second])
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
    func toolLoopWithoutResponseIDFallsBackToLocalReplayItems() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: #"{"city":"Sydney"}"#)]
            ),
            ModelResponse(outputText: "It is sunny."),
        ])
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [weatherTool(output: "sunny")])
        let runner = Runner()

        let result = try await runner.run(agent, input: "Weather?", context: ())

        #expect(result.toInputList() == [
            .message(role: "user", content: "Weather?"),
            .functionCall(callID: "call_1", name: "get_weather", arguments: #"{"city":"Sydney"}"#),
            .functionCallOutput(callID: "call_1", output: "sunny"),
            .message(role: "assistant", content: "It is sunny."),
        ])
        let requests = await model.requests
        #expect(requests[1].input == .items([
            .message(role: "user", content: "Weather?"),
            .functionCall(callID: "call_1", name: "get_weather", arguments: #"{"city":"Sydney"}"#),
            .functionCallOutput(callID: "call_1", output: "sunny"),
        ]))
        #expect(requests[1].previousResponseID == nil)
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
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])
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
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [weatherTool()])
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
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [weatherTool()])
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
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])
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
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [tool])
        let runner = Runner()

        await #expect(throws: AgentError.maxTurnsExceeded) {
            _ = try await runner.run(agent, input: "Weather?", context: (), maxTurns: 1)
        }
        let requests = await model.requests
        #expect(requests.count == 1)
        #expect(await recorder.values == ["invoked"])
    }

    @Test
    func stopOnFirstToolWithOneMaxTurnReturnsToolOutput() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")],
                usage: Usage(requests: 1, inputTokens: 2, outputTokens: 3, totalTokens: 5)
            ),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            functionTools: [weatherTool(output: "sunny")]
        )

        let result = try await Runner().run(agent, input: "Weather?", context: (), maxTurns: 1)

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
        #expect(result.toInputList() == [
            .message(role: "user", content: "Weather?"),
            .functionCall(callID: "call_1", name: "get_weather", arguments: "{}"),
            .functionCallOutput(callID: "call_1", output: "sunny"),
        ])
        #expect(await model.requests.count == 1)
    }

    @Test
    func stopOnFirstToolExecutesAllToolCallsAndFinalizesFirstOutput() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [
                    FunctionCall(callID: "call_1", name: "first", arguments: "{}"),
                    FunctionCall(callID: "call_2", name: "second", arguments: "{}"),
                ]
            ),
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
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            functionTools: [first, second]
        )

        let result = try await Runner().run(agent, input: "Use tools", context: ())

        #expect(result.finalOutput == "one")
        #expect(await recorder.values == ["first", "second"])
        #expect(result.newItems.count == 4)
        #expect(result.newItems.contains(.toolCallOutput(ToolCallOutputItem(
            agent: RunItemAgent(name: "test"),
            callID: "call_2",
            output: "two"
        ))))
    }

    @Test
    func stopAtToolNamesFinalizesFirstMatchingExecutedTool() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [
                    FunctionCall(callID: "call_1", name: "first", arguments: "{}"),
                    FunctionCall(callID: "call_2", name: "target", arguments: "{}"),
                ]
            ),
        ])
        let first = FunctionTool<Void>(name: "first", parameters: objectSchema) { _, _ in "ignored" }
        let target = FunctionTool<Void>(name: "target", parameters: objectSchema) { _, _ in "matched" }
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopAtToolNames(["target"]),
            functionTools: [first, target]
        )

        let result = try await Runner().run(agent, input: "Use tools", context: ())

        #expect(result.finalOutput == "matched")
        #expect(await model.requests.count == 1)
    }

    @Test
    func stopAtToolNamesUnmatchedContinuesToSecondModelRequest() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "other", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let other = FunctionTool<Void>(name: "other", parameters: objectSchema) { _, _ in "ignored" }
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopAtToolNames(["target"]),
            functionTools: [other]
        )

        let result = try await Runner().run(agent, input: "Use tool", context: ())

        #expect(result.finalOutput == "Done")
        #expect(result.lastResponseID == "resp_2")
        #expect(await model.requests.count == 2)
    }

    @Test
    func structuredOutputParsesToolFinalOutput() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "answer", arguments: "{}")]
            ),
        ])
        let tool = FunctionTool<Void>(name: "answer", parameters: objectSchema) { _, _ in
            #"{"answer":"from tool"}"#
        }
        let agent = Agent<Void, Answer>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            functionTools: [tool],
            outputSchema: answerOutputSchema
        )

        let result = try await Runner().run(agent, input: "Answer?", context: ())

        #expect(result.finalOutput == Answer(answer: "from tool"))
    }

    @Test
    func outputGuardrailRunsOnToolFinalOutput() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
        ])
        let guardrail = OutputGuardrail<Void, String>(name: "block") { _, _, output in
            #expect(output == "blocked")
            return GuardrailFunctionOutput(tripwireTriggered: true)
        }
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            functionTools: [weatherTool(output: "blocked")],
            outputGuardrails: [guardrail]
        )

        await #expect(throws: OutputGuardrailTripwireTriggered<String>.self) {
            _ = try await Runner().run(agent, input: "Weather?", context: ())
        }
    }

    @Test
    func toolGuardrailsAndLifecycleHooksRunBeforeToolFinalization() async throws {
        let events = ToolRecorder()
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "lookup", arguments: "{}")]
            ),
        ])
        let inputGuardrail = ToolInputGuardrail<Void>(name: "input") { _ in
            await events.append("input guardrail")
            return .allow()
        }
        let outputGuardrail = ToolOutputGuardrail<Void>(name: "output") { _ in
            await events.append("output guardrail")
            return .allow()
        }
        let tool = FunctionTool<Void>(
            name: "lookup",
            parameters: objectSchema,
            inputGuardrails: [inputGuardrail],
            outputGuardrails: [outputGuardrail]
        ) { _, _ in
            await events.append("invoke")
            return "tool result"
        }
        let hooks = RunHooks<Void, String>(
            onAgentEnd: { _, _, output in await events.append("agent end \(output)") },
            onToolStart: { _, _, _, _ in await events.append("tool start") },
            onToolEnd: { _, _, _, _, _ in await events.append("tool end") }
        )
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            functionTools: [tool]
        )

        let result = try await Runner().run(agent, input: "Lookup", context: (), hooks: hooks)

        #expect(result.finalOutput == "tool result")
        #expect(await events.values == [
            "input guardrail",
            "tool start",
            "invoke",
            "output guardrail",
            "tool end",
            "agent end tool result",
        ])
    }

    @Test
    func enabledHandoffSerializesAsFunctionToolWithDefaults() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Done"),
        ])
        let target = TextAgent<Void>(
            name: "Spanish Agent",
            model: model,
            handoffDescription: "Use for Spanish language requests."
        )
        let source = TextAgent<Void>(
            name: "Source",
            model: model,
            handoffs: [Handoff(agent: target)]
        )
        let runner = Runner()

        _ = try await runner.run(source, input: "Hola", context: ())

        let requests = await model.requests
        #expect(requests.first?.tools == [
            .function(
                name: "transfer_to_spanish_agent",
                description: "Handoff to the Spanish Agent agent to handle the request. Use for Spanish language requests.",
                parameters: emptyStrictObjectSchema,
                strict: true
            ),
        ])
    }

    @Test
    func disabledHandoffIsNotAdvertisedAndReturnedCallIsUnknownTool() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            ),
        ])
        let target = TextAgent<Void>(name: "Target", model: model)
        let source = TextAgent<Void>(
            name: "Source",
            model: model,
            handoffs: [Handoff(agent: target, isEnabled: false)]
        )
        let runner = Runner()

        await #expect(throws: AgentError.unknownTool(name: "transfer_to_target")) {
            _ = try await runner.run(source, input: "Transfer", context: ())
        }
        let requests = await model.requests
        #expect(requests.count == 1)
        #expect(requests[0].tools.isEmpty)
    }

    @Test
    func singleHandoffSwitchesToTargetAndEmitsDeterministicOutput() async throws {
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
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            handoffs: [Handoff(agent: target)]
        )
        let runner = Runner()

        let result = try await runner.run(source, input: "Transfer", context: ())

        #expect(result.finalOutput == "Target answer")
        #expect(result.lastAgent.name == "Target")
        #expect(result.newItems == [
            .handoffCall(HandoffCallItem(
                agent: RunItemAgent(name: "Source"),
                targetAgent: RunItemAgent(name: "Target"),
                callID: "call_1",
                name: "transfer_to_target",
                arguments: "{}",
                responseID: "resp_1"
            )),
            .handoffOutput(HandoffOutputItem(
                sourceAgent: RunItemAgent(name: "Source"),
                targetAgent: RunItemAgent(name: "Target"),
                callID: "call_1",
                output: #"{"assistant":"Target"}"#
            )),
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "Target"),
                text: "Target answer",
                responseID: "resp_2"
            )),
        ])
        let targetRequests = await targetModel.requests
        #expect(targetRequests.map(\.input) == [
            .functionCallOutputs([FunctionCallOutput(callID: "call_1", output: #"{"assistant":"Target"}"#)]),
        ])
        #expect(targetRequests.first?.previousResponseID == "resp_1")
    }

    @Test
    func handoffWithoutResponseIDFallsBackToLocalReplayItems() async throws {
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            ),
        ])
        let targetModel = FakeModel(responses: [
            ModelResponse(outputText: "Target answer"),
        ])
        let target = TextAgent<Void>(name: "Target", model: targetModel)
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            handoffs: [Handoff(agent: target)]
        )
        let runner = Runner()

        let result = try await runner.run(source, input: "Transfer", context: ())

        #expect(result.toInputList() == [
            .message(role: "user", content: "Transfer"),
            .functionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}"),
            .functionCallOutput(callID: "call_1", output: #"{"assistant":"Target"}"#),
            .message(role: "assistant", content: "Target answer"),
        ])
        let targetRequests = await targetModel.requests
        #expect(targetRequests.first?.input == .items([
            .message(role: "user", content: "Transfer"),
            .functionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}"),
            .functionCallOutput(callID: "call_1", output: #"{"assistant":"Target"}"#),
        ]))
        #expect(targetRequests.first?.previousResponseID == nil)
    }

    @Test
    func handoffOutputEscapesTargetAgentNameAsJSONString() async throws {
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer", arguments: "{}")]
            ),
        ])
        let targetModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let target = TextAgent<Void>(name: #"Target "Quoted"\Name"#, model: targetModel)
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            handoffs: [Handoff(agent: target, toolName: "transfer")]
        )
        let runner = Runner()

        _ = try await runner.run(source, input: "Transfer", context: ())

        let targetRequests = await targetModel.requests
        #expect(targetRequests.first?.input == .functionCallOutputs([
            FunctionCallOutput(callID: "call_1", output: #"{"assistant":"Target \"Quoted\"\\Name"}"#),
        ]))
    }

    @Test
    func targetTurnUsesTargetInstructionsModelToolsAndOutputSchema() async throws {
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            ),
        ])
        let targetModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_2", outputText: #"{"answer":"target"}"#),
        ])
        let target = Agent<Void, Answer>(
            name: "Target",
            instructions: "Target instructions.",
            model: targetModel,
            functionTools: [weatherTool(output: "target weather")],
            outputSchema: answerOutputSchema
        )
        let source = Agent<Void, Answer>(
            name: "Source",
            instructions: "Source instructions.",
            model: sourceModel,
            handoffs: [Handoff(agent: target)],
            outputSchema: answerOutputSchema
        )
        let runner = Runner()

        let result = try await runner.run(source, input: "Transfer", context: ())

        #expect(result.finalOutput == Answer(answer: "target"))
        #expect(result.lastAgent.name == "Target")
        let targetRequests = await targetModel.requests
        #expect(targetRequests.count == 1)
        #expect(targetRequests[0].systemInstructions == "Target instructions.")
        #expect(targetRequests[0].tools == [
            .function(
                name: "get_weather",
                description: "Gets weather.",
                parameters: objectSchema,
                strict: true
            ),
        ])
        #expect(targetRequests[0].outputFormat == answerOutputFormat)
    }

    @Test
    func mixedToolAndAcceptedHandoffSkipsToolFinalizationForThatTurn() async throws {
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [
                    FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}"),
                    FunctionCall(callID: "call_2", name: "transfer_to_target", arguments: "{}"),
                ]
            ),
        ])
        let targetModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_2", outputText: "Target answer"),
        ])
        let target = TextAgent<Void>(name: "Target", model: targetModel)
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            toolUseBehavior: .stopOnFirstTool,
            functionTools: [weatherTool(output: "tool answer")],
            handoffs: [Handoff(agent: target)]
        )

        let result = try await Runner().run(source, input: "Transfer", context: ())

        #expect(result.finalOutput == "Target answer")
        #expect(result.lastAgent.name == "Target")
        #expect(await sourceModel.requests.count == 1)
        #expect(await targetModel.requests.count == 1)
    }

    @Test
    func handoffTurnRecomputesModelSettingsFromTargetAgentAndSameRunOverride() async throws {
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            ),
        ])
        let targetModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_2", outputText: "Target answer"),
        ])
        let target = TextAgent<Void>(
            name: "Target",
            model: targetModel,
            modelSettings: ModelSettings(
                temperature: 0.3,
                topP: 0.7,
                maxTokens: 200,
                parallelToolCalls: true,
                toolChoice: ModelToolChoice.none,
                store: false
            )
        )
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            modelSettings: ModelSettings(
                temperature: 0.1,
                topP: 0.5,
                maxTokens: 100,
                parallelToolCalls: false,
                toolChoice: .auto,
                store: true
            ),
            handoffs: [Handoff(agent: target)]
        )
        let runner = Runner()

        _ = try await runner.run(
            source,
            input: "Transfer",
            context: (),
            modelSettings: ModelSettings(temperature: 0.9, toolChoice: .required)
        )

        let sourceRequests = await sourceModel.requests
        #expect(sourceRequests.first?.modelSettings == ModelSettings(
            temperature: 0.9,
            topP: 0.5,
            maxTokens: 100,
            parallelToolCalls: false,
            toolChoice: .required,
            store: true
        ))
        let targetRequests = await targetModel.requests
        #expect(targetRequests.first?.modelSettings == ModelSettings(
            temperature: 0.9,
            topP: 0.7,
            maxTokens: 200,
            parallelToolCalls: true,
            toolChoice: .required,
            store: false
        ))
    }

    @Test
    func handoffMarksSourceAgentToolChoiceForLaterResetInSameRun() async throws {
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_3", outputText: "Source answer"),
        ])
        let targetModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_2",
                functionCalls: [FunctionCall(callID: "call_2", name: "transfer_to_source", arguments: "{}")]
            ),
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

        _ = try await Runner().run(
            source,
            input: "Transfer",
            context: (),
            modelSettings: ModelSettings(toolChoice: .required)
        )

        let sourceRequests = await sourceModel.requests
        #expect(sourceRequests.map(\.modelSettings.toolChoice) == [.required, nil])
        let targetRequests = await targetModel.requests
        #expect(targetRequests.map(\.modelSettings.toolChoice) == [.required])
    }

    @Test
    func multipleHandoffsAcceptsFirstAndBalancesIgnoredCalls() async throws {
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [
                    FunctionCall(callID: "call_1", name: "transfer_to_first", arguments: "{}"),
                    FunctionCall(callID: "call_2", name: "transfer_to_second", arguments: "{}"),
                ]
            ),
        ])
        let firstModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_2", outputText: "First answer"),
        ])
        let secondModel = FakeModel()
        let first = TextAgent<Void>(name: "First", model: firstModel)
        let second = TextAgent<Void>(name: "Second", model: secondModel)
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            handoffs: [Handoff(agent: first), Handoff(agent: second)]
        )
        let runner = Runner()

        let result = try await runner.run(source, input: "Transfer", context: ())

        #expect(result.lastAgent.name == "First")
        #expect(result.newItems == [
            .handoffCall(HandoffCallItem(
                agent: RunItemAgent(name: "Source"),
                targetAgent: RunItemAgent(name: "First"),
                callID: "call_1",
                name: "transfer_to_first",
                arguments: "{}",
                responseID: "resp_1"
            )),
            .handoffCall(HandoffCallItem(
                agent: RunItemAgent(name: "Source"),
                targetAgent: RunItemAgent(name: "Second"),
                callID: "call_2",
                name: "transfer_to_second",
                arguments: "{}",
                responseID: "resp_1"
            )),
            .handoffOutput(HandoffOutputItem(
                sourceAgent: RunItemAgent(name: "Source"),
                targetAgent: RunItemAgent(name: "First"),
                callID: "call_1",
                output: #"{"assistant":"First"}"#
            )),
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "First"),
                text: "First answer",
                responseID: "resp_2"
            )),
        ])
        let firstRequests = await firstModel.requests
        #expect(firstRequests.map(\.input) == [
            .functionCallOutputs([
                FunctionCallOutput(callID: "call_1", output: #"{"assistant":"First"}"#),
                FunctionCallOutput(callID: "call_2", output: "Multiple handoffs detected, ignoring this one."),
            ]),
        ])
        #expect(await secondModel.responseCount == 0)
    }

    @Test
    func mixedToolAndHandoffExecutesBothAndSubmitsBothOutputs() async throws {
        let sourceModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [
                    FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}"),
                    FunctionCall(callID: "call_2", name: "transfer_to_target", arguments: "{}"),
                ]
            ),
        ])
        let targetModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_2", outputText: "Target answer"),
        ])
        let target = TextAgent<Void>(name: "Target", model: targetModel)
        let source = TextAgent<Void>(
            name: "Source",
            model: sourceModel,
            functionTools: [weatherTool(output: "sunny")],
            handoffs: [Handoff(agent: target)]
        )
        let runner = Runner()

        let result = try await runner.run(source, input: "Transfer", context: ())

        #expect(result.newItems == [
            .toolCall(ToolCallItem(
                agent: RunItemAgent(name: "Source"),
                callID: "call_1",
                name: "get_weather",
                arguments: "{}",
                responseID: "resp_1"
            )),
            .handoffCall(HandoffCallItem(
                agent: RunItemAgent(name: "Source"),
                targetAgent: RunItemAgent(name: "Target"),
                callID: "call_2",
                name: "transfer_to_target",
                arguments: "{}",
                responseID: "resp_1"
            )),
            .toolCallOutput(ToolCallOutputItem(
                agent: RunItemAgent(name: "Source"),
                callID: "call_1",
                output: "sunny"
            )),
            .handoffOutput(HandoffOutputItem(
                sourceAgent: RunItemAgent(name: "Source"),
                targetAgent: RunItemAgent(name: "Target"),
                callID: "call_2",
                output: #"{"assistant":"Target"}"#
            )),
            .messageOutput(MessageOutputItem(
                agent: RunItemAgent(name: "Target"),
                text: "Target answer",
                responseID: "resp_2"
            )),
        ])
        let targetRequests = await targetModel.requests
        #expect(targetRequests.map(\.input) == [
            .functionCallOutputs([
                FunctionCallOutput(callID: "call_1", output: "sunny"),
                FunctionCallOutput(callID: "call_2", output: #"{"assistant":"Target"}"#),
            ]),
        ])
        #expect(result.toInputList() == [
            .message(role: "user", content: "Transfer"),
            .functionCall(callID: "call_1", name: "get_weather", arguments: "{}"),
            .functionCall(callID: "call_2", name: "transfer_to_target", arguments: "{}"),
            .functionCallOutput(callID: "call_1", output: "sunny"),
            .functionCallOutput(callID: "call_2", output: #"{"assistant":"Target"}"#),
            .message(role: "assistant", content: "Target answer"),
        ])
    }

    @Test
    func maxTurnsWithPendingHandoffThrowsAfterInvokingHandoff() async throws {
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}")]
            ),
        ])
        let recorder = ToolRecorder()
        let handoff = Handoff<Void, String>(
            toolName: "transfer_to_target",
            toolDescription: "Transfer.",
            agentName: "Target",
            isEnabled: { _, _ in true }
        ) { _, _ in
            await recorder.append("invoked")
            return TextAgent<Void>(name: "Target", model: model)
        }
        let source = TextAgent<Void>(name: "Source", model: model, handoffs: [handoff])
        let runner = Runner()

        await #expect(throws: AgentError.maxTurnsExceeded) {
            _ = try await runner.run(source, input: "Transfer", context: (), maxTurns: 1)
        }
        #expect(await recorder.values == ["invoked"])
    }

    @Test
    func sessionedRunsSendHistoryAndPersistOnlyNewTurns() async throws {
        let session = MemorySession()
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "First answer"),
            ModelResponse(responseID: "resp_2", outputText: "Second answer"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)
        let runner = Runner()

        let first = try await runner.run(agent, input: "First?", context: (), session: session)
        let second = try await runner.run(agent, input: "Second?", context: (), session: session)

        #expect(first.modelInput == .items([.message(role: "user", content: "First?")]))
        #expect(second.modelInput == .items([
            .message(role: "user", content: "First?"),
            .message(role: "assistant", content: "First answer"),
            .message(role: "user", content: "Second?"),
        ]))
        let requests = await model.requests
        #expect(requests.map(\.input) == [
            .items([.message(role: "user", content: "First?")]),
            .items([
                .message(role: "user", content: "First?"),
                .message(role: "assistant", content: "First answer"),
                .message(role: "user", content: "Second?"),
            ]),
        ])
        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "First?"),
            .message(role: "assistant", content: "First answer"),
            .message(role: "user", content: "Second?"),
            .message(role: "assistant", content: "Second answer"),
        ])
    }

    @Test
    func sessionSettingsLimitAppliesToFetchedHistory() async throws {
        let session = MemorySession(initialItems: [
            .message(role: "user", content: "Old"),
            .message(role: "assistant", content: "Recent"),
        ])
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        _ = try await Runner().run(
            agent,
            input: "Now",
            context: (),
            session: session,
            sessionSettings: SessionSettings(limit: 1)
        )

        let requests = await model.requests
        #expect(requests.first?.input == .items([
            .message(role: "assistant", content: "Recent"),
            .message(role: "user", content: "Now"),
        ]))
    }

    @Test
    func sessionAndPreviousResponseIDThrowsBeforeModelCall() async throws {
        let session = MemorySession()
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Unused"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        await #expect(throws: AgentError.invalidRunConfiguration(
            message: "Session and previousResponseID cannot be used together."
        )) {
            _ = try await Runner().run(
                agent,
                input: "Hello",
                context: (),
                previousResponseID: "resp_previous",
                session: session
            )
        }
        #expect(await model.requests.isEmpty)
    }

    @Test
    func sessionAndConversationIDThrowsBeforeModelCall() async throws {
        let session = MemorySession()
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "Unused"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model)

        await #expect(throws: AgentError.invalidRunConfiguration(
            message: "Session and conversationID cannot be used together."
        )) {
            _ = try await Runner().run(
                agent,
                input: "Hello",
                context: (),
                conversationID: "conv_123",
                session: session
            )
        }
        #expect(await model.requests.isEmpty)
    }

    @Test
    func sessionToolLoopPersistsCurrentInputToolItemsAndAssistant() async throws {
        let session = MemorySession()
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
            ModelResponse(responseID: "resp_2", outputText: "Done"),
        ])
        let agent = TextAgent<Void>(name: "test", model: model, functionTools: [weatherTool(output: "sunny")])

        _ = try await Runner().run(agent, input: "Weather?", context: (), session: session)

        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "Weather?"),
            .functionCall(callID: "call_1", name: "get_weather", arguments: "{}"),
            .functionCallOutput(callID: "call_1", output: "sunny"),
            .message(role: "assistant", content: "Done"),
        ])
    }

    @Test
    func sessionHandoffPersistsHandoffItemsAndFinalAssistant() async throws {
        let session = MemorySession()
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
        let source = TextAgent<Void>(name: "Source", model: sourceModel, handoffs: [Handoff(agent: target)])

        _ = try await Runner().run(source, input: "Transfer", context: (), session: session)

        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "Transfer"),
            .functionCall(callID: "call_1", name: "transfer_to_target", arguments: "{}"),
            .functionCallOutput(callID: "call_1", output: #"{"assistant":"Target"}"#),
            .message(role: "assistant", content: "Target answer"),
        ])
    }

    @Test
    func sessionStructuredOutputPersistsRawAssistantText() async throws {
        let session = MemorySession()
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: #"{"answer":"42"}"#),
        ])
        let agent = Agent<Void, Answer>(name: "test", model: model, outputSchema: answerOutputSchema)

        _ = try await Runner().run(agent, input: "Answer?", context: (), session: session)

        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "Answer?"),
            .message(role: "assistant", content: #"{"answer":"42"}"#),
        ])
    }

    @Test
    func sessionOutputGuardrailTripwirePersistsNothing() async throws {
        let session = MemorySession()
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: "blocked"),
        ])
        let guardrail = OutputGuardrail<Void, String>(name: "block") { _, _, _ in
            GuardrailFunctionOutput(tripwireTriggered: true)
        }
        let agent = TextAgent<Void>(name: "test", model: model, outputGuardrails: [guardrail])

        do {
            _ = try await Runner().run(agent, input: "Hello", context: (), session: session)
            Issue.record("Expected output guardrail tripwire")
        } catch is OutputGuardrailTripwireTriggered<String> {}

        #expect(try await session.getItems(limit: nil).isEmpty)
    }

    @Test
    func sessionInputGuardrailTripwirePersistsCurrentInputOnly() async throws {
        let session = MemorySession()
        let model = FakeModel()
        let guardrail = InputGuardrail<Void, String>(name: "block") { _, _, _ in
            GuardrailFunctionOutput(tripwireTriggered: true)
        }
        let agent = TextAgent<Void>(name: "test", model: model, inputGuardrails: [guardrail])

        do {
            _ = try await Runner().run(agent, input: "Hello", context: (), session: session)
            Issue.record("Expected input guardrail tripwire")
        } catch is InputGuardrailTripwireTriggered {}

        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "Hello"),
        ])
        #expect(await model.requests.isEmpty)
    }

    @Test
    func sessionPersistsToolFinalHistoryWithoutAssistantMessage() async throws {
        let session = MemorySession()
        let model = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "get_weather", arguments: "{}")]
            ),
        ])
        let agent = TextAgent<Void>(
            name: "test",
            model: model,
            toolUseBehavior: .stopOnFirstTool,
            functionTools: [weatherTool(output: "sunny")]
        )

        _ = try await Runner().run(agent, input: "Weather?", context: (), session: session)

        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "Weather?"),
            .functionCall(callID: "call_1", name: "get_weather", arguments: "{}"),
            .functionCallOutput(callID: "call_1", output: "sunny"),
        ])
    }

    @Test
    func sessionModelToolAndParseErrorsPersistNothing() async throws {
        let missingOutputSession = MemorySession()
        let missingOutputModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: nil),
        ])
        await #expect(throws: AgentError.missingFinalOutput) {
            _ = try await Runner().run(
                TextAgent<Void>(name: "test", model: missingOutputModel),
                input: "Hello",
                context: (),
                session: missingOutputSession
            )
        }
        #expect(try await missingOutputSession.getItems(limit: nil).isEmpty)

        let toolFailureSession = MemorySession()
        let toolFailureModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_1",
                functionCalls: [FunctionCall(callID: "call_1", name: "fail", arguments: "{}")]
            ),
        ])
        let failingTool = FunctionTool<Void>(name: "fail", parameters: objectSchema) { _, _ in
            throw TestToolError()
        }
        await #expect(throws: AgentError.toolInvocationFailed(name: "fail")) {
            _ = try await Runner().run(
                TextAgent<Void>(name: "test", model: toolFailureModel, functionTools: [failingTool]),
                input: "Use tool",
                context: (),
                session: toolFailureSession
            )
        }
        #expect(try await toolFailureSession.getItems(limit: nil).isEmpty)

        let invalidOutputSession = MemorySession()
        let invalidOutputModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_1", outputText: #"{"answer":}"#),
        ])
        do {
            _ = try await Runner().run(
                Agent<Void, Answer>(name: "test", model: invalidOutputModel, outputSchema: answerOutputSchema),
                input: "Answer?",
                context: (),
                session: invalidOutputSession
            )
            Issue.record("Expected invalid final output")
        } catch AgentError.invalidFinalOutput(let rawOutput, _) {
            #expect(rawOutput == #"{"answer":}"#)
        }
        #expect(try await invalidOutputSession.getItems(limit: nil).isEmpty)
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

private actor UsageRecorder {
    private(set) var values: [Usage] = []

    func record(_ usage: Usage) {
        values.append(usage)
    }
}

private actor InstructionRecorder {
    private(set) var values: [String] = []

    var count: Int {
        values.count
    }

    func append(_ value: String) {
        values.append(value)
    }
}

private struct TestToolError: Error {}

private struct DynamicInstructionError: Error {}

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

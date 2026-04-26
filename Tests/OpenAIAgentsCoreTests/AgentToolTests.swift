import Foundation
import OpenAIAgentsCore
import OpenAIAgentsTesting
import Testing

@Suite
struct AgentToolTests {
    @Test
    func codeInterpreterToolDefaultsToAutoContainer() {
        let tool = CodeInterpreterTool()

        #expect(tool.container == .auto(fileIDs: [], memoryLimit: nil))
    }

    @Test
    func codeInterpreterToolStoresExplicitContainerID() {
        let tool = CodeInterpreterTool(container: .id("cntr_123"))

        #expect(tool.container == .id("cntr_123"))
    }

    @Test
    func codeInterpreterToolStoresAutoFilesAndMemoryLimit() {
        let tool = CodeInterpreterTool(container: .auto(
            fileIDs: ["file_123"],
            memoryLimit: .fourGB
        ))

        #expect(tool.container == .auto(fileIDs: ["file_123"], memoryLimit: .fourGB))
    }

    @Test
    func imageGenerationToolStoresProperties() {
        let tool = ImageGenerationTool(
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

        #expect(tool.model == "gpt-image-1")
        #expect(tool.action == .edit)
        #expect(tool.size == .square)
        #expect(tool.quality == .high)
        #expect(tool.inputFidelity == .high)
        #expect(tool.inputImageMask == ImageGenerationInputImageMask(
            fileID: "file_mask",
            imageURL: "https://example.com/mask.png"
        ))
        #expect(tool.outputFormat == .webp)
        #expect(tool.background == .transparent)
        #expect(tool.moderation == .low)
        #expect(tool.outputCompression == 80)
        #expect(tool.partialImages == 3)
    }

    @Test
    func fileSearchToolStoresFiltersAndRankingOptions() {
        let filters = FileSearchFilter.compound(FileSearchCompoundFilter(
            type: .and,
            filters: [
                .comparison(FileSearchComparisonFilter(
                    type: .eq,
                    key: "topic",
                    value: .string("swift")
                )),
                .comparison(FileSearchComparisonFilter(
                    type: .gte,
                    key: "rank",
                    value: .integer(10)
                )),
            ]
        ))
        let rankingOptions = FileSearchRankingOptions(
            ranker: .default2024_11_15,
            scoreThreshold: 0.42,
            hybridSearch: FileSearchHybridSearch(
                embeddingWeight: 0.7,
                textWeight: 0.3
            )
        )

        let tool = FileSearchTool(
            vectorStoreIDs: ["vs_123"],
            filters: filters,
            maxNumResults: 12,
            rankingOptions: rankingOptions,
            includeSearchResults: true
        )

        #expect(tool.vectorStoreIDs == ["vs_123"])
        #expect(tool.filters == filters)
        #expect(tool.maxNumResults == 12)
        #expect(tool.rankingOptions == rankingOptions)
        #expect(tool.rankingOptions?.hybridSearch?.embeddingWeight == 0.7)
        #expect(tool.rankingOptions?.hybridSearch?.textWeight == 0.3)
        #expect(tool.includeSearchResults)
    }

    @Test
    func webSearchToolDefaultsAndStoresProperties() {
        let defaults = WebSearchTool()
        #expect(defaults.searchContextSize == .medium)
        #expect(defaults.userLocation == nil)
        #expect(defaults.filters == nil)
        #expect(defaults.externalWebAccess == nil)
        #expect(defaults.includeSources == false)

        let location = WebSearchUserLocation(
            country: "US",
            city: "San Francisco",
            region: "CA",
            timezone: "America/Los_Angeles"
        )
        let filters = WebSearchFilters(allowedDomains: ["example.com"])
        let configured = WebSearchTool(
            searchContextSize: .high,
            userLocation: location,
            filters: filters,
            externalWebAccess: false,
            includeSources: true
        )

        #expect(configured.searchContextSize == .high)
        #expect(configured.userLocation == location)
        #expect(configured.filters == filters)
        #expect(configured.externalWebAccess == false)
        #expect(configured.includeSources)
    }

    @Test
    func emptyToolsLiteralUsesHostedCapableInitializer() {
        let agent = TextAgent<Void>(name: "test", model: FakeModel(), tools: [])

        #expect(agent.tools.isEmpty)
    }

    @Test
    func sameLabelFunctionToolArrayLiteralCompiles() {
        let tool = compatibilityTool()
        let agent = TextAgent<Void>(name: "test", model: FakeModel(), tools: [tool])

        #expect(agent.tools.count == 1)
    }

    @Test
    func sameLabelTypedFunctionToolArrayCompiles() {
        let tools: [FunctionTool<Void>] = [compatibilityTool()]
        let agent = TextAgent<Void>(name: "test", model: FakeModel(), tools: tools)

        #expect(agent.tools.count == 1)
    }

    @Test
    func metadataUsesDerivedNameRequiredDescriptionAndStrictSchema() async throws {
        let agent = TextAgent<Void>(name: "Research Agent!", model: FakeModel())

        let tool = try agent.asTool(description: "Research a topic.")

        #expect(tool.name == "research_agent_")
        #expect(tool.description == "Research a topic.")
        #expect(tool.strict)
        #expect(tool.parameters == agentToolSchema)
    }

    @Test
    func metadataUsesExplicitName() async throws {
        let agent = TextAgent<Void>(name: "Research Agent!", model: FakeModel())

        let tool = try agent.asTool(name: "research", description: "Research a topic.")

        #expect(tool.name == "research")
        #expect(tool.description == "Research a topic.")
    }

    @Test
    func invalidDerivedNameThrowsInvalidRunConfigurationDuringConstruction() async throws {
        let agent = TextAgent<Void>(name: "!!!", model: FakeModel())

        #expect(throws: AgentError.invalidRunConfiguration(
            message: "Agent tool name must contain at least one ASCII letter, digit, or underscore."
        )) {
            _ = try agent.asTool(description: "Invalid name.")
        }
    }

    @Test
    func emptyExplicitNameThrowsInvalidRunConfigurationDuringConstruction() async throws {
        let agent = TextAgent<Void>(name: "Child", model: FakeModel())

        #expect(throws: AgentError.invalidRunConfiguration(
            message: "Agent tool name cannot be empty."
        )) {
            _ = try agent.asTool(name: "", description: "Invalid name.")
        }
    }

    @Test
    func nestedRunReceivesOnlyDecodedToolInputAndParentContinues() async throws {
        let parentModel = FakeModel(responses: [
            ModelResponse(
                responseID: "resp_parent_1",
                functionCalls: [
                    FunctionCall(
                        callID: "call_1",
                        name: "child_agent",
                        arguments: #"{"input":"child prompt"}"#
                    ),
                ]
            ),
            ModelResponse(responseID: "resp_parent_2", outputText: "parent final"),
        ])
        let childModel = FakeModel(responses: [
            ModelResponse(responseID: "resp_child_1", outputText: "child final"),
        ])
        let child = TextAgent<Void>(name: "Child Agent", model: childModel)
        let parent = TextAgent<Void>(
            name: "Parent",
            model: parentModel,
            functionTools: [try child.asTool(description: "Run the child agent.")]
        )

        let result = try await Runner().run(parent, input: "parent prompt", context: ())

        #expect(result.finalOutput == "parent final")
        let childRequests = await childModel.requests
        #expect(childRequests.map(\.input) == [.text("child prompt")])
        #expect(childRequests.map(\.previousResponseID) == [nil])

        let parentRequests = await parentModel.requests
        #expect(parentRequests.count == 2)
        #expect(parentRequests[1].input == .functionCallOutputs([
            FunctionCallOutput(callID: "call_1", output: "child final"),
        ]))
    }

    @Test
    func stringOutputAgentToolReturnsNestedFinalOutput() async throws {
        let childModel = FakeModel(responses: [
            ModelResponse(outputText: "nested final"),
        ])
        let child = TextAgent<Void>(name: "Child", model: childModel)
        let tool = try child.asTool(description: "Run child.")

        let output = try await tool.invoke(RunContext(()), #"{"input":"go"}"#)

        #expect(output == "nested final")
    }

    @Test
    func genericAgentToolReturnsExtractorOutput() async throws {
        let childModel = FakeModel(responses: [
            ModelResponse(outputText: #"{"answer":"nested answer"}"#),
        ])
        let child = Agent<Void, Answer>(
            name: "Structured Child",
            model: childModel,
            outputSchema: answerOutputSchema
        )
        let tool = try child.asTool(description: "Run structured child.") { result in
            result.finalOutput.answer
        }

        let output = try await tool.invoke(RunContext(()), #"{"input":"go"}"#)

        #expect(output == "nested answer")
    }

    @Test
    func disabledAgentToolIsAbsentFromSerializedModelTools() async throws {
        let model = FakeModel(responses: [
            ModelResponse(outputText: "done"),
        ])
        let child = TextAgent<Void>(name: "Child", model: FakeModel())
        let parent = TextAgent<Void>(
            name: "Parent",
            model: model,
            functionTools: [
                try child.asTool(
                    description: "Disabled child.",
                    isEnabled: { _ in false }
                ),
            ]
        )

        _ = try await Runner().run(parent, input: "hello", context: ())

        let requests = await model.requests
        #expect(requests.first?.tools.isEmpty == true)
    }

    @Test
    func mcpAgentToolIsSentAsModelTool() async throws {
        let mcpTool = MCPTool(serverLabel: "deepwiki", endpoint: .serverURL("https://mcp.example.com"))
        let model = FakeModel(responses: [
            ModelResponse(outputText: "done"),
        ])
        let agent = TextAgent<Void>(
            name: "Parent",
            model: model,
            tools: [.mcp(mcpTool)]
        )

        _ = try await Runner().run(agent, input: "hello", context: ())

        let requests = await model.requests
        #expect(requests.first?.tools == [.mcp(mcpTool)])
    }

    @Test
    func mcpAgentToolRemainsWhenDisabledFunctionToolIsFiltered() async throws {
        let mcpTool = MCPTool(serverLabel: "deepwiki", endpoint: .connectorID("conn_123"))
        let model = FakeModel(responses: [
            ModelResponse(outputText: "done"),
        ])
        let child = TextAgent<Void>(name: "Child", model: FakeModel())
        let parent = TextAgent<Void>(
            name: "Parent",
            model: model,
            tools: [
                .function(try child.asTool(
                    description: "Disabled child.",
                    isEnabled: { _ in false }
                )),
                .mcp(mcpTool),
            ]
        )

        _ = try await Runner().run(parent, input: "hello", context: ())

        let requests = await model.requests
        #expect(requests.first?.tools == [.mcp(mcpTool)])
    }

    @Test(arguments: [
        "not-json",
        "{}",
        #"{"input":1}"#,
        #"{"input":"go","extra":1}"#,
    ])
    func invalidToolInputIsRejected(arguments: String) async throws {
        let child = TextAgent<Void>(name: "Child", model: FakeModel())
        let tool = try child.asTool(description: "Run child.")

        await #expect(throws: AgentError.invalidRunConfiguration(
            message: "Agent tool arguments must be a JSON object with a string input field."
        )) {
            _ = try await tool.invoke(RunContext(()), arguments)
        }
    }

    @Test
    func injectedRunnerIsUsedForNestedRun() async throws {
        let traceProcessor = InMemoryTraceProcessor()
        let injectedRunner = Runner(tracing: TracingConfiguration(
            isEnabled: true,
            processors: [traceProcessor]
        ))
        let childModel = FakeModel(responses: [
            ModelResponse(outputText: "nested final"),
        ])
        let child = TextAgent<Void>(name: "Child", model: childModel)
        let tool = try child.asTool(
            description: "Run child.",
            runner: injectedRunner
        )

        _ = try await tool.invoke(RunContext(()), #"{"input":"go"}"#)

        let events = await traceProcessor.events
        #expect(events.contains { event in
            if case .traceStart(let trace) = event {
                return trace.name == "Child"
            }
            return false
        })
    }
}

private struct Answer: Decodable, Sendable, Equatable {
    let answer: String
}

private let answerOutputSchema = OutputSchema<Answer>(
    name: "answer",
    schema: [
        "type": .string("object"),
        "properties": .object([
            "answer": .object([
                "type": .string("string"),
            ]),
        ]),
        "required": .array([.string("answer")]),
        "additionalProperties": .bool(false),
    ]
)

private let agentToolSchema: JSONSchema = [
    "type": .string("object"),
    "properties": .object([
        "input": .object([
            "type": .string("string"),
        ]),
    ]),
    "required": .array([
        .string("input"),
    ]),
    "additionalProperties": .bool(false),
]

private func compatibilityTool() -> FunctionTool<Void> {
    FunctionTool<Void>(
        name: "compatibility_tool",
        parameters: ["type": .string("object")]
    ) { _, _ in
        "ok"
    }
}

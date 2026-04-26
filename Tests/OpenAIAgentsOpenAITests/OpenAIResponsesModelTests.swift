import Foundation
import OpenAI
import OpenAIAgentsCore
import OpenAIAgentsOpenAI
import OpenAITesting
import Testing

@Suite
struct OpenAIResponsesModelTests {
    @Test
    func requestMapsToResponsesCreate() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            systemInstructions: "Be brief.",
            input: .text("Hello"),
            previousResponseID: "resp_previous"
        ))

        let request = try #require(transport.requests.first)
        #expect(request.method == "POST")
        #expect(request.url.path == "/v1/responses")

        let body = try requestObject(from: request)
        #expect(body["model"] as? String == "gpt-4.1-mini")
        #expect(body["input"] as? String == "Hello")
        #expect(body["instructions"] as? String == "Be brief.")
        #expect(body["previous_response_id"] as? String == "resp_previous")
        #expect(body["text"] == nil)
    }

    @Test
    func requestEncodesConversation() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(input: .text("Hello"), conversationID: "conv_123"))

        let body = try requestObject(from: try #require(transport.requests.first))
        #expect(body["conversation"] as? String == "conv_123")
    }

    @Test
    func requestMapsPromptToResponsesCreate() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(
                id: "pmpt_123",
                version: "1",
                variables: ["city": .string("Sydney")]
            ),
            input: .text("Hello")
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let prompt = try #require(body["prompt"] as? [String: Any])
        #expect(prompt["id"] as? String == "pmpt_123")
        #expect(prompt["version"] as? String == "1")
        #expect(prompt["variables"] as? [String: String] == ["city": "Sydney"])
        #expect(body["prompt_id"] == nil)
        #expect(body["model"] == nil)
    }

    @Test
    func requestMapsPromptVariablesToResponsesCreate() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(
                id: "pmpt_123",
                variables: [
                    "city": .string("Sydney"),
                    "summary": .inputText("Summarize this."),
                    "image": .inputImage(ModelInputImage(
                        imageURL: "https://example.com/image.png",
                        detail: .high
                    )),
                    "file": .inputFile(ModelInputFile(
                        fileID: "file_doc",
                        filename: "file.pdf",
                        detail: .low
                    )),
                ]
            ),
            input: .text("Hello")
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let prompt = try #require(body["prompt"] as? [String: Any])
        let variables = try #require(prompt["variables"] as? [String: Any])
        #expect(variables["city"] as? String == "Sydney")
        let text = try #require(variables["summary"] as? [String: Any])
        #expect(text["type"] as? String == "input_text")
        #expect(text["text"] as? String == "Summarize this.")
        let image = try #require(variables["image"] as? [String: Any])
        #expect(image["type"] as? String == "input_image")
        #expect(image["image_url"] as? String == "https://example.com/image.png")
        #expect(image["detail"] as? String == "high")
        let file = try #require(variables["file"] as? [String: Any])
        #expect(file["type"] as? String == "input_file")
        #expect(file["file_id"] as? String == "file_doc")
        #expect(file["filename"] as? String == "file.pdf")
        #expect(file["detail"] as? String == "low")
    }

    @Test
    func requestOmitsPreviousResponseIDWhenConversationIDExists() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            previousResponseID: "resp_previous",
            conversationID: "conv_123"
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        #expect(body["conversation"] as? String == "conv_123")
        #expect(body["previous_response_id"] == nil)
    }

    @Test
    func streamingRequestPreservesConversationAndOmitsPreviousResponseIDWhenConversationIDExists() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueStream(chunks: [
            OpenAIStreamChunk(data: Data(#"{"type":"response.completed","response":{"id":"resp_123","output_text":"Hello"}}"#.utf8)),
        ])
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        for try await _ in model.streamResponse(ModelRequest(
            input: .text("Hello"),
            previousResponseID: "resp_previous",
            conversationID: "conv_123"
        )) {}

        let body = try requestObject(from: try #require(transport.requests.first))
        #expect(body["conversation"] as? String == "conv_123")
        #expect(body["previous_response_id"] == nil)
        #expect(body["stream"] as? Bool == true)
    }

    @Test
    func streamingRequestMapsPromptToResponsesCreate() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueStream(chunks: [
            OpenAIStreamChunk(data: Data(#"{"type":"response.completed","response":{"id":"resp_123","output_text":"Hello"}}"#.utf8)),
        ])
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        for try await _ in model.streamResponse(ModelRequest(
            prompt: Prompt(
                id: "pmpt_123",
                version: "1",
                variables: ["city": .string("Sydney")]
            ),
            input: .text("Hello")
        )) {}

        let body = try requestObject(from: try #require(transport.requests.first))
        let prompt = try #require(body["prompt"] as? [String: Any])
        #expect(prompt["id"] as? String == "pmpt_123")
        #expect(prompt["version"] as? String == "1")
        #expect(prompt["variables"] as? [String: String] == ["city": "Sydney"])
        #expect(body["stream"] as? Bool == true)
    }

    @Test
    func streamingRequestRejectsInvalidNoPromptToolChoiceBeforeSendingRequest() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueStream(chunks: [
            OpenAIStreamChunk(data: Data(#"{"type":"response.completed","response":{"id":"resp_123","output_text":"Hello"}}"#.utf8)),
        ])
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        await #expect(throws: AgentError.self) {
            for try await _ in model.streamResponse(ModelRequest(
                input: .text("Hello"),
                modelSettings: ModelSettings(toolChoice: .function(name: "missing"))
            )) {}
        }
        #expect(transport.requests.isEmpty)
    }

    @Test
    func topLevelOutputTextMapsToModelResponse() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(id: "resp_123", outputText: "Top level text"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: "Hello"))

        #expect(response == ModelResponse(responseID: "resp_123", outputText: "Top level text"))
    }

    @Test
    func responseUsageMapsToModelResponseUsage() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(OpenAIHTTPResponse(
            statusCode: 200,
            headers: [:],
            body: Data("""
            {
              "id": "resp_usage",
              "status": "completed",
              "output_text": "Hello",
              "usage": { "input_tokens": 3, "output_tokens": 4, "total_tokens": 7 }
            }
            """.utf8)
        ))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: "Hello"))

        #expect(response.usage == Usage(requests: 1, inputTokens: 3, outputTokens: 4, totalTokens: 7))
    }

    @Test
    func missingResponseUsageMapsToZeroUsage() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(id: "resp_123", outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: "Hello"))

        #expect(response.usage == Usage())
    }

    @Test
    func nestedOutputTextMapsThroughOpenAIResponseOutputText() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(OpenAIHTTPResponse(
            statusCode: 200,
            headers: [:],
            body: Data("""
            {
              "id": "resp_nested",
              "output": [
                {
                  "id": "msg_1",
                  "type": "message",
                  "content": [
                    {
                      "type": "output_text",
                      "text": "Nested "
                    },
                    {
                      "type": "output_text",
                      "text": "text"
                    }
                  ]
                }
              ]
            }
            """.utf8)
        ))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: "Hello"))

        #expect(response == ModelResponse(responseID: "resp_nested", outputText: "Nested text"))
    }

    @Test
    func requestEncodesFunctionToolsIncludingSchemaAndStrict() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [
                .function(
                    name: "get_weather",
                    description: "Gets weather.",
                    parameters: [
                        "type": .string("object"),
                        "properties": .object([
                            "city": .object(["type": .string("string")]),
                        ]),
                        "required": .array([.string("city")]),
                    ],
                    strict: true
                ),
            ]
        ))

        let request = try #require(transport.requests.first)
        let body = try requestObject(from: request)
        let tools = try #require(body["tools"] as? [[String: Any]])
        let tool = try #require(tools.first)
        #expect(tool["type"] as? String == "function")
        #expect(tool["name"] as? String == "get_weather")
        #expect(tool["description"] as? String == "Gets weather.")
        #expect(tool["strict"] as? Bool == true)
        let parameters = try #require(tool["parameters"] as? [String: Any])
        #expect(parameters["type"] as? String == "object")
        #expect((parameters["required"] as? [String]) == ["city"])
        let properties = try #require(parameters["properties"] as? [String: Any])
        let city = try #require(properties["city"] as? [String: Any])
        #expect(city["type"] as? String == "string")
    }

    @Test
    func requestEncodesFileSearchToolAndInclude() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [
                .fileSearch(FileSearchTool(
                    vectorStoreIDs: ["vs_123"],
                    maxNumResults: 12,
                    includeSearchResults: true
                )),
            ],
            include: [.fileSearchResults]
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [[String: Any]])
        let tool = try #require(tools.first)
        #expect(tool["type"] as? String == "file_search")
        #expect(tool["vector_store_ids"] as? [String] == ["vs_123"])
        #expect(tool["max_num_results"] as? Int == 12)
        #expect(body["include"] as? [String] == ["file_search_call.results"])
    }

    @Test
    func requestEncodesFileSearchFiltersRankingOptionsAndInclude() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [
                .fileSearch(FileSearchTool(
                    vectorStoreIDs: ["vs_123"],
                    filters: .compound(FileSearchCompoundFilter(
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
                    )),
                    maxNumResults: 12,
                    rankingOptions: FileSearchRankingOptions(
                        ranker: .default2024_11_15,
                        scoreThreshold: 0.42,
                        hybridSearch: FileSearchHybridSearch(
                            embeddingWeight: 0.7,
                            textWeight: 0.3
                        )
                    ),
                    includeSearchResults: true
                )),
            ],
            include: [.fileSearchResults]
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [[String: Any]])
        let tool = try #require(tools.first)
        #expect(tool["type"] as? String == "file_search")
        #expect(tool["vector_store_ids"] as? [String] == ["vs_123"])
        #expect(tool["max_num_results"] as? Int == 12)
        #expect(body["include"] as? [String] == ["file_search_call.results"])

        let filters = try #require(tool["filters"] as? [String: Any])
        #expect(filters["type"] as? String == "and")
        let nestedFilters = try #require(filters["filters"] as? [[String: Any]])
        #expect(nestedFilters.count == 2)
        #expect(nestedFilters[0]["type"] as? String == "eq")
        #expect(nestedFilters[0]["key"] as? String == "topic")
        #expect(nestedFilters[0]["value"] as? String == "swift")
        #expect(nestedFilters[1]["type"] as? String == "gte")
        #expect(nestedFilters[1]["key"] as? String == "rank")
        #expect(nestedFilters[1]["value"] as? Int == 10)

        let rankingOptions = try #require(tool["ranking_options"] as? [String: Any])
        #expect(rankingOptions["ranker"] as? String == "default-2024-11-15")
        #expect(rankingOptions["score_threshold"] as? Double == 0.42)
        let hybridSearch = try #require(rankingOptions["hybrid_search"] as? [String: Any])
        #expect(hybridSearch["embedding_weight"] as? Double == 0.7)
        #expect(hybridSearch["text_weight"] as? Double == 0.3)
    }

    @Test
    func requestEncodesMinimalWebSearchTool() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [.webSearch(WebSearchTool(searchContextSize: .low))]
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [[String: Any]])
        let tool = try #require(tools.first)
        #expect(tool["type"] as? String == "web_search")
        #expect(tool["search_context_size"] as? String == "low")
        #expect(tool["user_location"] == nil)
        #expect(tool["filters"] == nil)
        #expect(tool["external_web_access"] == nil)
    }

    @Test
    func requestEncodesFullWebSearchToolAndInclude() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [.webSearch(WebSearchTool(
                searchContextSize: .high,
                userLocation: WebSearchUserLocation(
                    country: "US",
                    city: "San Francisco",
                    region: "CA",
                    timezone: "America/Los_Angeles"
                ),
                filters: WebSearchFilters(allowedDomains: ["example.com", "docs.example.com"]),
                externalWebAccess: false,
                includeSources: true
            ))],
            include: [.webSearchActionSources]
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [[String: Any]])
        let tool = try #require(tools.first)
        #expect(tool["type"] as? String == "web_search")
        #expect(tool["search_context_size"] as? String == "high")
        let location = try #require(tool["user_location"] as? [String: Any])
        #expect(location["type"] as? String == "approximate")
        #expect(location["country"] as? String == "US")
        #expect(location["city"] as? String == "San Francisco")
        #expect(location["region"] as? String == "CA")
        #expect(location["timezone"] as? String == "America/Los_Angeles")
        let filters = try #require(tool["filters"] as? [String: Any])
        #expect(filters["allowed_domains"] as? [String] == ["example.com", "docs.example.com"])
        #expect(tool["external_web_access"] as? Bool == false)
        #expect(body["include"] as? [String] == ["web_search_call.action.sources"])
    }

    @Test
    func requestEncodesDefaultCodeInterpreterTool() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [.codeInterpreter(CodeInterpreterTool())]
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [[String: Any]])
        let tool = try #require(tools.first)
        #expect(tool["type"] as? String == "code_interpreter")
        let container = try #require(tool["container"] as? [String: Any])
        #expect(container.keys.sorted() == ["type"])
        #expect(container["type"] as? String == "auto")
    }

    @Test
    func requestEncodesCodeInterpreterExistingContainerID() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [.codeInterpreter(CodeInterpreterTool(container: .id("cntr_123")))]
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [[String: Any]])
        let tool = try #require(tools.first)
        #expect(tool["type"] as? String == "code_interpreter")
        #expect(tool["container"] as? String == "cntr_123")
    }

    @Test
    func requestEncodesCodeInterpreterAutoFilesAndMemoryLimit() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [.codeInterpreter(CodeInterpreterTool(container: .auto(
                fileIDs: ["file_123"],
                memoryLimit: .fourGB
            )))]
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [[String: Any]])
        let tool = try #require(tools.first)
        #expect(tool["type"] as? String == "code_interpreter")
        let container = try #require(tool["container"] as? [String: Any])
        #expect(container["type"] as? String == "auto")
        #expect(container["file_ids"] as? [String] == ["file_123"])
        #expect(container["memory_limit"] as? String == "4g")
    }

    @Test
    func requestEncodesImageGenerationToolWithOptions() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [.imageGeneration(ImageGenerationTool(
                model: "gpt-image-1",
                action: .edit,
                size: .portrait,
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
            ))]
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [[String: Any]])
        let tool = try #require(tools.first)
        #expect(tool["type"] as? String == "image_generation")
        #expect(tool["model"] as? String == "gpt-image-1")
        #expect(tool["action"] as? String == "edit")
        #expect(tool["size"] as? String == "1024x1536")
        #expect(tool["quality"] as? String == "high")
        #expect(tool["input_fidelity"] as? String == "high")
        let mask = try #require(tool["input_image_mask"] as? [String: Any])
        #expect(mask["file_id"] as? String == "file_mask")
        #expect(mask["image_url"] as? String == "https://example.com/mask.png")
        #expect(tool["output_format"] as? String == "webp")
        #expect(tool["background"] as? String == "transparent")
        #expect(tool["moderation"] as? String == "low")
        #expect(tool["output_compression"] as? Int == 80)
        #expect(tool["partial_images"] as? Int == 3)
    }

    @Test
    func requestEncodesFunctionAndFileSearchToolsTogether() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Hello"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_tools", variables: ["city": .string("Sydney")]),
            input: .text("Hello"),
            tools: [
                .function(
                    name: "get_weather",
                    description: "Gets weather.",
                    parameters: ["type": .string("object")],
                    strict: true
                ),
                .fileSearch(FileSearchTool(vectorStoreIDs: ["vs_123"])),
            ]
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [[String: Any]])
        #expect(tools.count == 2)
        #expect(tools[0]["type"] as? String == "function")
        #expect(tools[0]["name"] as? String == "get_weather")
        #expect(tools[1]["type"] as? String == "file_search")
        #expect(tools[1]["vector_store_ids"] as? [String] == ["vs_123"])
        let prompt = try #require(body["prompt"] as? [String: Any])
        #expect(prompt["id"] as? String == "pmpt_tools")
    }

    @Test
    func requestEncodesFunctionCallOutputsAndPreviousResponseID() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .functionCallOutputs([
                FunctionCallOutput(callID: "call_1", output: "sunny"),
                FunctionCallOutput(callID: "call_2", output: "22C"),
            ]),
            previousResponseID: "resp_previous"
        ))

        let request = try #require(transport.requests.first)
        let body = try requestObject(from: request)
        #expect(body["previous_response_id"] as? String == "resp_previous")
        let input = try #require(body["input"] as? [[String: Any]])
        #expect(input.count == 2)
        #expect(input[0]["type"] as? String == "function_call_output")
        #expect(input[0]["call_id"] as? String == "call_1")
        #expect(input[0]["output"] as? String == "sunny")
        #expect(input[1]["type"] as? String == "function_call_output")
        #expect(input[1]["call_id"] as? String == "call_2")
        #expect(input[1]["output"] as? String == "22C")
    }

    @Test
    func requestEncodesReplayInputItems() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(input: .items([
            .message(role: "user", content: "Weather?"),
            .functionCall(callID: "call_1", name: "get_weather", arguments: #"{"city":"Sydney"}"#),
            .functionCallOutput(callID: "call_1", output: "sunny"),
        ])))

        let request = try #require(transport.requests.first)
        let body = try requestObject(from: request)
        let input = try #require(body["input"] as? [[String: Any]])
        #expect(input[0]["role"] as? String == "user")
        #expect(input[0]["content"] as? String == "Weather?")
        #expect(input[1]["type"] as? String == "function_call")
        #expect(input[1]["call_id"] as? String == "call_1")
        #expect(input[1]["name"] as? String == "get_weather")
        #expect(input[1]["arguments"] as? String == #"{"city":"Sydney"}"#)
        #expect(input[2]["type"] as? String == "function_call_output")
        #expect(input[2]["call_id"] as? String == "call_1")
        #expect(input[2]["output"] as? String == "sunny")
    }

    @Test
    func requestEncodesMCPApprovalResponseInputItem() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(input: .items([
            .mcpApprovalResponse(
                approvalRequestID: "mcp_approval_123",
                approve: true
            ),
        ])))

        let request = try #require(transport.requests.first)
        let body = try requestObject(from: request)
        let input = try #require(body["input"] as? [[String: Any]])
        #expect(input[0]["type"] as? String == "mcp_approval_response")
        #expect(input[0]["approval_request_id"] as? String == "mcp_approval_123")
        #expect(input[0]["approve"] as? Bool == true)
        #expect(input[0]["reason"] == nil)
        #expect(input[0]["id"] == nil)
    }

    @Test
    func requestEncodesMCPApprovalResponseInputItemWithPreviousResponseID() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .items([
                .mcpApprovalResponse(
                    approvalRequestID: "mcp_approval_456",
                    approve: false,
                    reason: "Needs a narrower query."
                ),
            ]),
            previousResponseID: "resp_previous"
        ))

        let request = try #require(transport.requests.first)
        let body = try requestObject(from: request)
        #expect(body["previous_response_id"] as? String == "resp_previous")
        let input = try #require(body["input"] as? [[String: Any]])
        #expect(input[0]["type"] as? String == "mcp_approval_response")
        #expect(input[0]["approval_request_id"] as? String == "mcp_approval_456")
        #expect(input[0]["approve"] as? Bool == false)
        #expect(input[0]["reason"] as? String == "Needs a narrower query.")
        #expect(input[0]["id"] == nil)
    }

    @Test
    func requestEncodesContentMessageInputItemsInOrder() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(input: .items([
            .contentMessage(role: "user", content: [
                .text("Use these."),
                .image(ModelInputImage(
                    imageURL: "https://example.com/image.png",
                    fileID: "file_image",
                    detail: .high
                )),
                .file(ModelInputFile(
                    fileData: "data:application/pdf;base64,abc",
                    fileURL: "https://example.com/file.pdf",
                    fileID: "file_doc",
                    filename: "file.pdf",
                    detail: .low
                )),
            ]),
            .message(role: "assistant", content: "Existing text message."),
        ])))

        let request = try #require(transport.requests.first)
        let body = try requestObject(from: request)
        let input = try #require(body["input"] as? [[String: Any]])
        let content = try #require(input[0]["content"] as? [[String: Any]])
        #expect(input[0]["role"] as? String == "user")
        #expect(content.count == 3)
        #expect(content[0]["type"] as? String == "input_text")
        #expect(content[0]["text"] as? String == "Use these.")
        #expect(content[1]["type"] as? String == "input_image")
        #expect(content[1]["image_url"] as? String == "https://example.com/image.png")
        #expect(content[1]["file_id"] as? String == "file_image")
        #expect(content[1]["detail"] as? String == "high")
        #expect(content[2]["type"] as? String == "input_file")
        #expect(content[2]["file_data"] as? String == "data:application/pdf;base64,abc")
        #expect(content[2]["file_url"] as? String == "https://example.com/file.pdf")
        #expect(content[2]["file_id"] as? String == "file_doc")
        #expect(content[2]["filename"] as? String == "file.pdf")
        #expect(content[2]["detail"] as? String == "low")
        #expect(input[1]["role"] as? String == "assistant")
        #expect(input[1]["content"] as? String == "Existing text message.")
    }

    @Test
    func requestEncodesOutputFormatAsJSONSchemaTextConfig() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            outputFormat: ModelOutputFormat(
                name: "Answer",
                description: "Answer schema.",
                schema: [
                    "type": .string("object"),
                    "properties": .object([
                        "answer": .object(["type": .string("string")]),
                    ]),
                    "required": .array([.string("answer")]),
                    "additionalProperties": .bool(false),
                ],
                strict: true
            )
        ))

        let request = try #require(transport.requests.first)
        let body = try requestObject(from: request)
        let text = try #require(body["text"] as? [String: Any])
        let format = try #require(text["format"] as? [String: Any])
        #expect(format["type"] as? String == "json_schema")
        #expect(format["name"] as? String == "Answer")
        #expect(format["description"] as? String == "Answer schema.")
        #expect(format["strict"] as? Bool == true)
        let schema = try #require(format["schema"] as? [String: Any])
        #expect(schema["type"] as? String == "object")
        #expect(schema["additionalProperties"] as? Bool == false)
        #expect(schema["required"] as? [String] == ["answer"])
    }

    @Test
    func requestEncodesSupportedModelSettingsAndOmitsNilFields() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [functionTool(name: "get_weather")],
            modelSettings: ModelSettings(
                temperature: 0.4,
                topP: 0.92,
                maxTokens: 512,
                parallelToolCalls: true,
                toolChoice: .function(name: "get_weather"),
                store: false,
                truncation: .auto,
                reasoning: ModelReasoning(effort: .low, summary: .detailed),
                verbosity: .high,
                metadata: ["request_id": "req_123"],
                maxToolCalls: 3
            )
        ))
        _ = try await model.getResponse(ModelRequest(input: .text("Hello")))

        let configuredBody = try requestObject(from: try #require(transport.requests.first))
        #expect(configuredBody["temperature"] as? Double == 0.4)
        #expect(configuredBody["top_p"] as? Double == 0.92)
        #expect(configuredBody["max_output_tokens"] as? Int == 512)
        #expect(configuredBody["parallel_tool_calls"] as? Bool == true)
        #expect(configuredBody["max_tool_calls"] as? Int == 3)
        #expect(configuredBody["store"] as? Bool == false)
        #expect(configuredBody["truncation"] as? String == "auto")
        let reasoning = try #require(configuredBody["reasoning"] as? [String: Any])
        #expect(reasoning["effort"] as? String == "low")
        #expect(reasoning["summary"] as? String == "detailed")
        let text = try #require(configuredBody["text"] as? [String: Any])
        #expect(text["verbosity"] as? String == "high")
        #expect(text["format"] == nil)
        #expect(configuredBody["metadata"] as? [String: String] == ["request_id": "req_123"])
        let toolChoice = try #require(configuredBody["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == "function")
        #expect(toolChoice["name"] as? String == "get_weather")

        let defaultBody = try requestObject(from: try #require(transport.requests.last))
        #expect(defaultBody["temperature"] == nil)
        #expect(defaultBody["top_p"] == nil)
        #expect(defaultBody["max_output_tokens"] == nil)
        #expect(defaultBody["parallel_tool_calls"] == nil)
        #expect(defaultBody["max_tool_calls"] == nil)
        #expect(defaultBody["tool_choice"] == nil)
        #expect(defaultBody["store"] == nil)
        #expect(defaultBody["truncation"] == nil)
        #expect(defaultBody["reasoning"] == nil)
        #expect(defaultBody["text"] == nil)
        #expect(defaultBody["metadata"] == nil)
    }

    @Test
    func requestEncodesOutputFormatAndVerbosityInSingleTextConfig() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            outputFormat: ModelOutputFormat(
                name: "Answer",
                schema: [
                    "type": .string("object"),
                    "properties": .object([
                        "answer": .object(["type": .string("string")]),
                    ]),
                ]
            ),
            modelSettings: ModelSettings(verbosity: .low)
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let text = try #require(body["text"] as? [String: Any])
        #expect(text["verbosity"] as? String == "low")
        let format = try #require(text["format"] as? [String: Any])
        #expect(format["type"] as? String == "json_schema")
        #expect(format["name"] as? String == "Answer")
    }

    @Test(arguments: [
        (ModelToolChoice.auto, "auto"),
        (ModelToolChoice.none, "none"),
        (ModelToolChoice.required, "required"),
    ])
    func requestEncodesScalarToolChoices(toolChoice: ModelToolChoice, expected: String) async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: toolChoice == .required ? [functionTool(name: "lookup")] : [],
            modelSettings: ModelSettings(toolChoice: toolChoice)
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        #expect(body["tool_choice"] as? String == expected)
    }

    @Test
    func requestEncodesFunctionToolChoice() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [functionTool(name: "lookup")],
            modelSettings: ModelSettings(toolChoice: .function(name: "lookup"))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == "function")
        #expect(toolChoice["name"] as? String == "lookup")
    }

    @Test(arguments: [
        (ModelToolChoice.hosted(.fileSearch), "file_search"),
        (ModelToolChoice.hosted(.webSearch), "web_search"),
        (ModelToolChoice.hosted(.codeInterpreter), "code_interpreter"),
        (ModelToolChoice.hosted(.imageGeneration), "image_generation"),
    ])
    func requestEncodesHostedToolChoices(toolChoice: ModelToolChoice, expected: String) async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: hostedTool(for: toolChoice),
            modelSettings: ModelSettings(toolChoice: toolChoice)
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == expected)
        #expect(toolChoice["name"] == nil)
    }

    @Test
    func requestEncodesMCPToolChoiceWithServerLabelOnly() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [.mcp(MCPTool(serverLabel: "deepwiki", endpoint: .serverURL("https://mcp.example.com")))],
            modelSettings: ModelSettings(toolChoice: .mcp(serverLabel: "deepwiki"))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice.keys.sorted() == ["server_label", "type"])
        #expect(toolChoice["type"] as? String == "mcp")
        #expect(toolChoice["server_label"] as? String == "deepwiki")
    }

    @Test
    func requestEncodesMCPToolChoiceWithServerLabelAndName() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [.mcp(MCPTool(
                serverLabel: "deepwiki",
                endpoint: .serverURL("https://mcp.example.com"),
                allowedTools: .names(["other"])
            ))],
            modelSettings: ModelSettings(toolChoice: .mcp(serverLabel: "deepwiki", name: "search"))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice.keys.sorted() == ["name", "server_label", "type"])
        #expect(toolChoice["type"] as? String == "mcp")
        #expect(toolChoice["server_label"] as? String == "deepwiki")
        #expect(toolChoice["name"] as? String == "search")
    }

    @Test(arguments: [
        ModelToolChoice.required,
        ModelToolChoice.function(name: "missing"),
        ModelToolChoice.hosted(.fileSearch),
        ModelToolChoice.hosted(.webSearch),
        ModelToolChoice.hosted(.codeInterpreter),
        ModelToolChoice.hosted(.imageGeneration),
        ModelToolChoice.hosted(HostedToolChoice(rawValue: "web_search_preview")),
        ModelToolChoice.mcp(serverLabel: "missing", name: "search"),
    ])
    func requestRejectsInvalidNoPromptToolChoices(toolChoice: ModelToolChoice) async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        await #expect(throws: AgentError.self) {
            _ = try await model.getResponse(ModelRequest(
                input: .text("Hello"),
                modelSettings: ModelSettings(toolChoice: toolChoice)
            ))
        }
        #expect(transport.requests.isEmpty)
    }

    @Test
    func requestRejectsNoPromptMCPToolChoiceWithDifferentServerLabelButDoesNotValidateName() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        await #expect(throws: AgentError.self) {
            _ = try await model.getResponse(ModelRequest(
                input: .text("Hello"),
                tools: [.mcp(MCPTool(
                    serverLabel: "deepwiki",
                    endpoint: .serverURL("https://mcp.example.com"),
                    allowedTools: .names(["allowed"])
                ))],
                modelSettings: ModelSettings(toolChoice: .mcp(serverLabel: "other", name: "blocked"))
            ))
        }
        #expect(transport.requests.isEmpty)
    }

    @Test
    func promptRequestPreservesHostedToolChoiceWithoutLocalToolsByDefault() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            modelSettings: ModelSettings(toolChoice: .hosted(.fileSearch))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == "file_search")
        #expect(body["tools"] == nil)
    }

    @Test
    func promptRequestPreservesFunctionToolChoiceWithoutLocalToolsByDefault() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            modelSettings: ModelSettings(toolChoice: .function(name: "lookup"))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == "function")
        #expect(toolChoice["name"] as? String == "lookup")
        #expect(body["tools"] == nil)
    }

    @Test
    func promptRequestPreservesMCPToolChoiceWithoutLocalToolsByDefault() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            modelSettings: ModelSettings(toolChoice: .mcp(serverLabel: "deepwiki", name: "search"))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == "mcp")
        #expect(toolChoice["server_label"] as? String == "deepwiki")
        #expect(toolChoice["name"] as? String == "search")
        #expect(body["tools"] == nil)
    }

    @Test
    func promptRequestPreservesRequiredToolChoice() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            modelSettings: ModelSettings(toolChoice: .required)
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        #expect(body["tool_choice"] as? String == "required")
    }

    @Test
    func promptRequestPreservesHostedToolChoiceWithMatchingLocalTool() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            tools: [.fileSearch(FileSearchTool(vectorStoreIDs: ["vs_123"]))],
            modelSettings: ModelSettings(toolChoice: .hosted(.fileSearch))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == "file_search")
    }

    @Test
    func promptRequestPreservesHostedToolChoiceWithNonMatchingLocalFunctionTool() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            tools: [
                .function(
                    name: "lookup",
                    description: "Looks up a value.",
                    parameters: [
                        "type": .string("object"),
                        "properties": .object([:]),
                    ],
                    strict: true
                ),
            ],
            modelSettings: ModelSettings(toolChoice: .hosted(.fileSearch))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == "file_search")
    }

    @Test
    func promptRequestPreservesNonMatchingFunctionToolChoiceWithLocalToolsByDefault() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            tools: [functionTool(name: "local_lookup")],
            modelSettings: ModelSettings(toolChoice: .function(name: "prompt_lookup"))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == "function")
        #expect(toolChoice["name"] as? String == "prompt_lookup")
    }

    @Test
    func promptRequestPreservesNonMatchingMCPToolChoiceWithLocalToolsByDefault() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            tools: [.mcp(MCPTool(serverLabel: "local", endpoint: .serverURL("https://mcp.example.com")))],
            modelSettings: ModelSettings(toolChoice: .mcp(serverLabel: "prompt", name: "search"))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == "mcp")
        #expect(toolChoice["server_label"] as? String == "prompt")
        #expect(toolChoice["name"] as? String == "search")
    }

    @Test
    func promptOverrideWithoutLocalToolsSendsEmptyTools() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            promptToolPolicy: .overridePromptTools
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [Any])
        #expect(tools.isEmpty)
    }

    @Test(arguments: [
        ModelToolChoice.required,
        ModelToolChoice.function(name: "lookup"),
        ModelToolChoice.hosted(.fileSearch),
        ModelToolChoice.hosted(.webSearch),
        ModelToolChoice.hosted(.codeInterpreter),
        ModelToolChoice.hosted(.imageGeneration),
        ModelToolChoice.mcp(serverLabel: "deepwiki", name: "search"),
    ])
    func promptOverrideWithoutLocalToolsRejectsToolOwnedChoices(toolChoice: ModelToolChoice) async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        await #expect(throws: AgentError.self) {
            _ = try await model.getResponse(ModelRequest(
                prompt: Prompt(id: "pmpt_123"),
                input: .text("Hello"),
                promptToolPolicy: .overridePromptTools,
                modelSettings: ModelSettings(toolChoice: toolChoice)
            ))
        }
        #expect(transport.requests.isEmpty)
    }

    @Test(arguments: [
        nil,
        ModelToolChoice.auto,
        ModelToolChoice.none,
    ])
    func promptOverrideWithoutLocalToolsAllowsNilAutoAndNone(toolChoice: ModelToolChoice?) async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            promptToolPolicy: .overridePromptTools,
            modelSettings: ModelSettings(toolChoice: toolChoice)
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let tools = try #require(body["tools"] as? [Any])
        #expect(tools.isEmpty)
        switch toolChoice {
        case nil:
            #expect(body["tool_choice"] == nil)
        case .some(.auto):
            #expect(body["tool_choice"] as? String == "auto")
        case .some(.none):
            #expect(body["tool_choice"] as? String == "none")
        default:
            Issue.record("Unexpected tool choice")
        }
    }

    @Test
    func promptOverrideWithLocalToolsRejectsNonMatchingFunctionToolChoice() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        await #expect(throws: AgentError.self) {
            _ = try await model.getResponse(ModelRequest(
                prompt: Prompt(id: "pmpt_123"),
                input: .text("Hello"),
                tools: [functionTool(name: "local_lookup")],
                promptToolPolicy: .overridePromptTools,
                modelSettings: ModelSettings(toolChoice: .function(name: "prompt_lookup"))
            ))
        }
        #expect(transport.requests.isEmpty)
    }

    @Test
    func promptOverrideWithLocalToolsAcceptsMatchingFunctionToolChoice() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "Done"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            prompt: Prompt(id: "pmpt_123"),
            input: .text("Hello"),
            tools: [functionTool(name: "local_lookup")],
            promptToolPolicy: .overridePromptTools,
            modelSettings: ModelSettings(toolChoice: .function(name: "local_lookup"))
        ))

        let body = try requestObject(from: try #require(transport.requests.first))
        let toolChoice = try #require(body["tool_choice"] as? [String: Any])
        #expect(toolChoice["type"] as? String == "function")
        #expect(toolChoice["name"] as? String == "local_lookup")
    }

    @Test
    func responseOutputFunctionCallsMapToModelResponse() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(OpenAIHTTPResponse(
            statusCode: 200,
            headers: [:],
            body: Data("""
            {
              "id": "resp_calls",
              "output": [
                {
                  "type": "function_call",
                  "call_id": "call_1",
                  "name": "get_weather",
                  "arguments": "{\\"city\\":\\"Sydney\\"}"
                },
                {
                  "type": "function_call",
                  "call_id": "call_2",
                  "name": "get_time",
                  "arguments": "{}"
                }
              ]
            }
            """.utf8)
        ))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: .text("Hello")))

        #expect(response == ModelResponse(
            responseID: "resp_calls",
            outputText: nil,
            functionCalls: [
                FunctionCall(callID: "call_1", name: "get_weather", arguments: #"{"city":"Sydney"}"#),
                FunctionCall(callID: "call_2", name: "get_time", arguments: "{}"),
            ]
        ))
    }

    @Test
    func responseOutputImageGenerationCallMapsToHostedToolCalls() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(OpenAIHTTPResponse(
            statusCode: 200,
            headers: [:],
            body: Data("""
            {
              "id": "resp_image",
              "output": [
                {
                  "id": "ig_123",
                  "type": "image_generation_call",
                  "status": "completed",
                  "result": "base64-result"
                },
                {
                  "type": "message",
                  "content": [
                    { "type": "output_text", "text": "Done" }
                  ]
                }
              ]
            }
            """.utf8)
        ))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: .text("Hello")))

        #expect(response == ModelResponse(
            responseID: "resp_image",
            outputText: "Done",
            hostedToolCalls: [
                HostedToolCall(
                    id: "ig_123",
                    type: "image_generation_call",
                    status: "completed",
                    result: "base64-result"
                ),
            ]
        ))
    }

    @Test
    func requestEncodesMCPToolThroughAgentsLayer() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(successResponse(outputText: "OK"))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        _ = try await model.getResponse(ModelRequest(
            input: .text("Hello"),
            tools: [
                .mcp(MCPTool(
                    serverLabel: "deepwiki",
                    endpoint: .serverURL("https://mcp.example.com"),
                    authorization: "Bearer token",
                    headers: ["X-Workspace": "openai-agents"],
                    allowedTools: .names(["search"]),
                    requireApproval: .filter(always: ["write"], never: ["read"]),
                    serverDescription: "Repository docs"
                )),
            ]
        ))

        let request = try #require(transport.requests.first)
        let object = try requestObject(from: request)
        let tools = try #require(object["tools"] as? [[String: Any]])
        let tool = try #require(tools.first)
        #expect(tool["type"] as? String == "mcp")
        #expect(tool["server_label"] as? String == "deepwiki")
        #expect(tool["server_url"] as? String == "https://mcp.example.com")
        #expect(tool["connector_id"] == nil)
        #expect(tool["authorization"] as? String == "Bearer token")
        #expect(tool["headers"] as? [String: String] == ["X-Workspace": "openai-agents"])
        #expect(tool["server_description"] as? String == "Repository docs")
        let allowedTools = try #require(tool["allowed_tools"] as? [String: Any])
        #expect(allowedTools["tool_names"] as? [String] == ["search"])
        let requireApproval = try #require(tool["require_approval"] as? [String: Any])
        let always = try #require(requireApproval["always"] as? [String: Any])
        let never = try #require(requireApproval["never"] as? [String: Any])
        #expect(always["tool_names"] as? [String] == ["write"])
        #expect(never["tool_names"] as? [String] == ["read"])
        #expect(object["include"] == nil)
    }

    @Test
    func responseOutputMCPCallMapsToHostedToolCalls() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(OpenAIHTTPResponse(
            statusCode: 200,
            headers: [:],
            body: Data("""
            {
              "id": "resp_mcp",
              "output": [
                {
                  "id": "mcp_123",
                  "type": "mcp_call",
                  "status": "completed",
                  "server_label": "deepwiki",
                  "name": "search",
                  "arguments": "{\\"query\\":\\"agents\\"}",
                  "output": "metadata",
                  "error": "tool failed"
                },
                {
                  "type": "message",
                  "content": [
                    { "type": "output_text", "text": "Done" }
                  ]
                }
              ]
            }
            """.utf8)
        ))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: .text("Hello")))

        #expect(response == ModelResponse(
            responseID: "resp_mcp",
            outputText: "Done",
            hostedToolCalls: [
                HostedToolCall(
                    id: "mcp_123",
                    type: "mcp_call",
                    status: "completed",
                    serverLabel: "deepwiki",
                    error: "tool failed",
                    name: "search",
                    arguments: #"{"query":"agents"}"#,
                    output: "metadata"
                ),
            ]
        ))
    }

    @Test
    func responseOutputMCPListToolsMapsToHostedToolCalls() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(OpenAIHTTPResponse(
            statusCode: 200,
            headers: [:],
            body: Data("""
            {
              "id": "resp_mcp_list",
              "output": [
                {
                  "id": "mcp_list_123",
                  "type": "mcp_list_tools",
                  "status": "completed",
                  "server_label": "deepwiki",
                  "output": "tools"
                }
              ]
            }
            """.utf8)
        ))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: .text("Hello")))

        #expect(response == ModelResponse(
            responseID: "resp_mcp_list",
            hostedToolCalls: [
                HostedToolCall(
                    id: "mcp_list_123",
                    type: "mcp_list_tools",
                    status: "completed",
                    serverLabel: "deepwiki",
                    output: "tools"
                ),
            ]
        ))
    }

    @Test
    func responseOutputMCPApprovalRequestMapsToHostedToolCalls() async throws {
        let transport = FakeOpenAITransport()
        transport.enqueueResponse(OpenAIHTTPResponse(
            statusCode: 200,
            headers: [:],
            body: Data("""
            {
              "id": "resp_mcp_approval",
              "output": [
                {
                  "id": "mcp_approval_123",
                  "type": "mcp_approval_request",
                  "status": "in_progress",
                  "approval_request_id": "approval_123",
                  "server_label": "deepwiki",
                  "name": "write_file",
                  "arguments": "{\\"path\\":\\"README.md\\"}"
                }
              ]
            }
            """.utf8)
        ))
        let client = OpenAIClient(apiKey: "test-key", transport: transport)
        let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

        let response = try await model.getResponse(ModelRequest(input: .text("Hello")))

        #expect(response == ModelResponse(
            responseID: "resp_mcp_approval",
            hostedToolCalls: [
                HostedToolCall(
                    id: "mcp_approval_123",
                    type: "mcp_approval_request",
                    status: "in_progress",
                    serverLabel: "deepwiki",
                    approvalRequestID: "approval_123",
                    name: "write_file",
                    arguments: #"{"path":"README.md"}"#
                ),
            ]
        ))
    }

    private func successResponse(id: String = "resp_123", outputText: String) -> OpenAIHTTPResponse {
        OpenAIHTTPResponse(
            statusCode: 200,
            headers: [:],
            body: Data(#"{"id":"\#(id)","status":"completed","output_text":"\#(outputText)"}"#.utf8)
        )
    }

    private func functionTool(name: String) -> ModelTool {
        .function(
            name: name,
            description: "Looks up a value.",
            parameters: [
                "type": .string("object"),
                "properties": .object([:]),
            ],
            strict: true
        )
    }

    private func hostedTool(for toolChoice: ModelToolChoice) -> [ModelTool] {
        switch toolChoice {
        case .hosted(.fileSearch):
            [.fileSearch(FileSearchTool(vectorStoreIDs: ["vs_123"]))]
        case .hosted(.webSearch):
            [.webSearch(WebSearchTool())]
        case .hosted(.codeInterpreter):
            [.codeInterpreter(CodeInterpreterTool())]
        case .hosted(.imageGeneration):
            [.imageGeneration(ImageGenerationTool())]
        default:
            []
        }
    }

    private func requestObject(from request: OpenAIHTTPRequest) throws -> [String: Any] {
        let body = try #require(request.body)
        return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }
}

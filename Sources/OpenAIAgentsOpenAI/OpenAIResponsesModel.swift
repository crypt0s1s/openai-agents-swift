import OpenAI
import OpenAIAgentsCore

public struct OpenAIResponsesModel: Model {
    public let client: OpenAIClient
    public let model: String

    public init(client: OpenAIClient, model: String) {
        self.client = client
        self.model = model
    }

    public func getResponse(_ request: ModelRequest) async throws -> ModelResponse {
        let response = try await client.responses.create(try openAIRequest(from: request))

        return modelResponse(from: response)
    }

    public func streamResponse(_ request: ModelRequest) -> AsyncThrowingStream<ModelStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var accumulator = OpenAIResponseStreamAccumulator()
                    var didYieldCompleted = false
                    for try await event in client.responses.createStreaming(try openAIRequest(from: request)) {
                        continuation.yield(.raw(type: event.type, data: event))
                        try accumulator.process(event)

                        if event.type == "response.output_text.delta", let delta = event.delta ?? event.text {
                            continuation.yield(.textDelta(delta))
                        }

                        if event.type == "response.completed" {
                            continuation.yield(.completed(modelResponse(from: accumulator)))
                            didYieldCompleted = true
                        }
                    }
                    guard didYieldCompleted else {
                        throw AgentError.missingFinalOutput
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func openAIRequest(from request: ModelRequest) throws -> OpenAIResponseCreateRequest {
        let tools = request.tools.map(openAITool)
        try validateToolChoice(
            request.modelSettings.toolChoice,
            prompt: request.prompt,
            tools: request.tools,
            promptToolPolicy: request.promptToolPolicy
        )
        return OpenAIResponseCreateRequest(
            model: request.prompt == nil ? model : nil,
            input: openAIInput(from: request.input),
            instructions: request.systemInstructions,
            prompt: openAIPrompt(from: request.prompt),
            previousResponseID: request.conversationID == nil ? request.previousResponseID : nil,
            conversation: request.conversationID,
            tools: tools,
            includeEmptyTools: request.prompt != nil
                && request.promptToolPolicy == .overridePromptTools
                && request.tools.isEmpty,
            include: request.include.map(openAIInclude),
            toolChoice: openAIToolChoice(
                from: request.modelSettings.toolChoice,
                tools: request.tools
            ),
            text: openAITextConfig(
                from: request.outputFormat,
                verbosity: request.modelSettings.verbosity
            ),
            maxOutputTokens: request.modelSettings.maxTokens,
            parallelToolCalls: request.modelSettings.parallelToolCalls,
            maxToolCalls: request.modelSettings.maxToolCalls,
            temperature: request.modelSettings.temperature,
            topP: request.modelSettings.topP,
            store: request.modelSettings.store,
            truncation: request.modelSettings.truncation.map { OpenAIResponseTruncation(rawValue: $0.rawValue) },
            reasoning: openAIReasoning(from: request.modelSettings.reasoning),
            metadata: request.modelSettings.metadata
        )
    }

    private func openAIPrompt(from prompt: Prompt?) -> OpenAIResponsePrompt? {
        guard let prompt else {
            return nil
        }
        return OpenAIResponsePrompt(
            id: prompt.id,
            version: prompt.version,
            variables: prompt.variables.mapValues { variable in
                switch variable {
                case let .string(value):
                    .string(value)
                case let .inputText(text):
                    .inputText(text)
                case let .inputImage(image):
                    .inputImage(OpenAIResponseInputImageContent(
                        imageURL: image.imageURL,
                        fileID: image.fileID,
                        detail: image.detail?.rawValue
                    ))
                case let .inputFile(file):
                    .inputFile(openAIInputFileContent(from: file))
                }
            }
        )
    }

    private func openAIInput(from input: ModelInput) -> OpenAIResponseInput {
        switch input {
        case let .text(text):
            .text(text)
        case let .items(items):
            .items(items.map(openAIInputItem))
        case let .functionCallOutputs(outputs):
            .items(outputs.map { output in
                .functionCallOutput(OpenAIResponseFunctionCallOutputInputItem(
                    callID: output.callID,
                    output: output.output
                ))
            })
        }
    }

    private func openAIInputItem(from item: ModelInputItem) -> OpenAIResponseInputItem {
        switch item {
        case let .message(role, content):
            .message(OpenAIResponseInputMessage(role: role, content: content))
        case let .contentMessage(role, content):
            .message(OpenAIResponseInputMessage(role: role, content: content.map(openAIInputContent)))
        case let .functionCall(callID, name, arguments):
            .functionCall(OpenAIResponseFunctionCallInputItem(
                callID: callID,
                name: name,
                arguments: arguments
            ))
        case let .functionCallOutput(callID, output):
            .functionCallOutput(OpenAIResponseFunctionCallOutputInputItem(
                callID: callID,
                output: output
            ))
        case let .mcpApprovalResponse(approvalRequestID, approve, reason):
            .mcpApprovalResponse(OpenAIResponseMCPApprovalResponseInputItem(
                approvalRequestID: approvalRequestID,
                approve: approve,
                reason: reason
            ))
        }
    }

    private func openAIInputContent(from content: ModelInputContent) -> OpenAIResponseInputContent {
        switch content {
        case let .text(text):
            .inputText(text)
        case let .image(image):
            .inputImage(OpenAIResponseInputImageContent(
                imageURL: image.imageURL,
                fileID: image.fileID,
                detail: image.detail?.rawValue
            ))
        case let .file(file):
            .inputFile(openAIInputFileContent(from: file))
        }
    }

    private func openAIInputFileContent(from file: ModelInputFile) -> OpenAIResponseInputFileContent {
        OpenAIResponseInputFileContent(
            fileID: file.fileID,
            fileData: file.fileData,
            fileURL: file.fileURL,
            filename: file.filename,
            detail: file.detail?.rawValue
        )
    }

    private func openAITool(from tool: ModelTool) -> OpenAIResponseTool {
        switch tool {
        case let .function(name, description, parameters, strict):
            .function(OpenAIResponseFunctionTool(
                name: name,
                parameters: openAIJSONSchema(from: parameters),
                description: description,
                strict: strict
            ))
        case let .fileSearch(tool):
            .fileSearch(OpenAIResponseFileSearchTool(
                vectorStoreIDs: tool.vectorStoreIDs,
                filters: tool.filters.map(openAIFileSearchFilter),
                maxNumResults: tool.maxNumResults.map(Int64.init),
                rankingOptions: tool.rankingOptions.map(openAIFileSearchRankingOptions)
            ))
        case let .webSearch(tool):
            .webSearch(OpenAIResponseWebSearchTool(
                searchContextSize: OpenAIResponseWebSearchContextSize(rawValue: tool.searchContextSize.rawValue),
                userLocation: tool.userLocation.map { location in
                    OpenAIResponseWebSearchUserLocation(
                        country: location.country,
                        city: location.city,
                        region: location.region,
                        timezone: location.timezone
                    )
                },
                filters: tool.filters.map { filters in
                    OpenAIResponseWebSearchFilters(allowedDomains: filters.allowedDomains)
                },
                externalWebAccess: tool.externalWebAccess
            ))
        case let .codeInterpreter(tool):
            .codeInterpreter(OpenAIResponseCodeInterpreterTool(
                container: openAICodeInterpreterContainer(from: tool.container)
            ))
        case let .imageGeneration(tool):
            .imageGeneration(OpenAIResponseImageGenerationTool(
                model: tool.model,
                action: tool.action.map { OpenAIResponseImageGenerationAction(rawValue: $0.rawValue) },
                size: tool.size.map { OpenAIResponseImageGenerationSize(rawValue: $0.rawValue) },
                quality: tool.quality.map { OpenAIResponseImageGenerationQuality(rawValue: $0.rawValue) },
                inputFidelity: tool.inputFidelity.map { OpenAIResponseImageGenerationInputFidelity(rawValue: $0.rawValue) },
                inputImageMask: tool.inputImageMask.map { mask in
                    OpenAIResponseImageGenerationInputImageMask(
                        fileID: mask.fileID,
                        imageURL: mask.imageURL
                    )
                },
                outputFormat: tool.outputFormat.map { OpenAIResponseImageGenerationOutputFormat(rawValue: $0.rawValue) },
                background: tool.background.map { OpenAIResponseImageGenerationBackground(rawValue: $0.rawValue) },
                moderation: tool.moderation.map { OpenAIResponseImageGenerationModeration(rawValue: $0.rawValue) },
                outputCompression: tool.outputCompression,
                partialImages: tool.partialImages
            ))
        case let .mcp(tool):
            .mcp(OpenAIResponseMCPTool(
                serverLabel: tool.serverLabel,
                endpoint: openAIMCPToolEndpoint(from: tool.endpoint),
                authorization: tool.authorization,
                headers: tool.headers,
                allowedTools: openAIMCPAllowedTools(from: tool.allowedTools),
                requireApproval: openAIMCPRequireApproval(from: tool.requireApproval),
                serverDescription: tool.serverDescription
            ))
        }
    }

    private func openAIMCPToolEndpoint(
        from endpoint: MCPToolEndpoint?
    ) -> OpenAIResponseMCPToolEndpoint? {
        switch endpoint {
        case nil:
            nil
        case let .serverURL(url):
            .serverURL(url)
        case let .connectorID(id):
            .connectorID(id)
        }
    }

    private func openAIMCPAllowedTools(
        from allowedTools: MCPAllowedTools?
    ) -> OpenAIResponseMCPAllowedTools? {
        switch allowedTools {
        case nil:
            nil
        case let .names(names):
            .names(names)
        }
    }

    private func openAIMCPRequireApproval(
        from requireApproval: MCPRequireApproval?
    ) -> OpenAIResponseMCPRequireApproval? {
        switch requireApproval {
        case nil:
            nil
        case .never:
            .never
        case .always:
            .always
        case let .filter(always, never):
            .filter(always: always, never: never)
        }
    }

    private func openAICodeInterpreterContainer(
        from container: CodeInterpreterContainer
    ) -> OpenAIResponseCodeInterpreterContainer {
        switch container {
        case let .auto(fileIDs, memoryLimit):
            .auto(
                fileIDs: fileIDs,
                memoryLimit: memoryLimit.map { OpenAIResponseCodeInterpreterMemoryLimit(rawValue: $0.rawValue) }
            )
        case let .id(id):
            .id(id)
        }
    }

    private func openAIInclude(from include: ModelRequestInclude) -> OpenAIResponseIncludable {
        switch include {
        case .fileSearchResults:
            .fileSearchCallResults
        case .webSearchActionSources:
            .webSearchCallActionSources
        }
    }

    private func openAIToolChoice(
        from toolChoice: ModelToolChoice?,
        tools: [ModelTool]
    ) -> OpenAIResponseToolChoice? {
        switch toolChoice {
        case nil:
            return nil
        case .some(.auto):
            return .auto
        case .some(.none):
            return OpenAIResponseToolChoice.none
        case .some(.required):
            return .required
        case let .some(.function(name)):
            return .function(name: name)
        case let .some(.hosted(choice)):
            return .hosted(type: OpenAIResponseHostedToolChoiceType(rawValue: choice.rawValue))
        case let .some(.mcp(serverLabel, name)):
            return .mcp(serverLabel: serverLabel, name: name)
        }
    }

    private func validateToolChoice(
        _ toolChoice: ModelToolChoice?,
        prompt: Prompt?,
        tools: [ModelTool],
        promptToolPolicy: PromptToolPolicy
    ) throws {
        guard prompt == nil || promptToolPolicy == .overridePromptTools else {
            return
        }

        switch toolChoice {
        case nil, .some(.auto), .some(.none):
            return
        case .some(.required):
            guard !tools.isEmpty else {
                throw AgentError.invalidRunConfiguration(
                    message: "tool_choice required requires at least one outgoing tool."
                )
            }
        case let .some(.function(name)):
            guard tools.contains(where: { tool in
                guard case let .function(toolName, _, _, _) = tool else {
                    return false
                }
                return toolName == name
            }) else {
                throw AgentError.invalidRunConfiguration(
                    message: "tool_choice function '\(name)' does not match any outgoing function tool."
                )
            }
        case let .some(.hosted(choice)):
            guard tools.contains(where: { tool in
                switch (choice, tool) {
                case (.fileSearch, .fileSearch),
                     (.webSearch, .webSearch),
                     (.codeInterpreter, .codeInterpreter),
                     (.imageGeneration, .imageGeneration):
                    true
                default:
                    false
                }
            }) else {
                throw AgentError.invalidRunConfiguration(
                    message: "tool_choice hosted '\(choice.rawValue)' does not match any outgoing hosted tool."
                )
            }
        case let .some(.mcp(serverLabel, _)):
            guard tools.contains(where: { tool in
                guard case let .mcp(mcpTool) = tool else {
                    return false
                }
                return mcpTool.serverLabel == serverLabel
            }) else {
                throw AgentError.invalidRunConfiguration(
                    message: "tool_choice mcp server_label '\(serverLabel)' does not match any outgoing MCP tool."
                )
            }
        }
    }

    private func openAITextConfig(
        from outputFormat: ModelOutputFormat?,
        verbosity: ModelTextVerbosity?
    ) -> OpenAIResponseTextConfig? {
        guard outputFormat != nil || verbosity != nil else {
            return nil
        }

        return OpenAIResponseTextConfig(
            format: outputFormat.map { outputFormat in
                .jsonSchema(
                    name: outputFormat.name,
                    schema: openAIJSONSchema(from: outputFormat.schema),
                    description: outputFormat.description,
                    strict: outputFormat.strict
                )
            },
            verbosity: verbosity.map { OpenAIResponseTextVerbosity(rawValue: $0.rawValue) }
        )
    }

    private func openAIReasoning(from reasoning: ModelReasoning?) -> OpenAIResponseReasoning? {
        reasoning.map { reasoning in
            OpenAIResponseReasoning(
                effort: reasoning.effort.map { OpenAIResponseReasoningEffort(rawValue: $0.rawValue) },
                summary: reasoning.summary.map { OpenAIResponseReasoningSummary(rawValue: $0.rawValue) }
            )
        }
    }

    private func openAIJSONSchema(from schema: JSONSchema) -> OpenAIJSONSchema {
        schema.mapValues(openAIJSONValue)
    }

    private func openAIJSONValue(from value: JSONValue) -> OpenAIJSONValue {
        switch value {
        case .null:
            .null
        case let .bool(value):
            .bool(value)
        case let .integer(value):
            .integer(value)
        case let .number(value):
            .number(value)
        case let .string(value):
            .string(value)
        case let .array(value):
            .array(value.map(openAIJSONValue))
        case let .object(value):
            .object(value.mapValues(openAIJSONValue))
        }
    }

    private func openAIFileSearchFilter(from filter: FileSearchFilter) -> OpenAIFileSearchFilter {
        switch filter {
        case let .comparison(filter):
            .comparison(OpenAIFileSearchComparisonFilter(
                type: OpenAIVectorStoreSearchComparisonFilterType(rawValue: filter.type.rawValue),
                key: filter.key,
                value: openAIJSONValue(from: filter.value)
            ))
        case let .compound(filter):
            .compound(OpenAIFileSearchCompoundFilter(
                type: OpenAIVectorStoreSearchCompoundFilterType(rawValue: filter.type.rawValue),
                filters: filter.filters.map(openAIFileSearchFilter)
            ))
        }
    }

    private func openAIFileSearchRankingOptions(from options: FileSearchRankingOptions) -> OpenAIResponseFileSearchRankingOptions {
        OpenAIResponseFileSearchRankingOptions(
            ranker: options.ranker.map { OpenAIResponseFileSearchRanker(rawValue: $0.rawValue) },
            scoreThreshold: options.scoreThreshold,
            hybridSearch: options.hybridSearch.map {
                OpenAIResponseFileSearchHybridSearch(
                    embeddingWeight: $0.embeddingWeight,
                    textWeight: $0.textWeight
                )
            }
        )
    }

    private func functionCalls(from response: OpenAIResponse) -> [FunctionCall] {
        response.output?
            .filter { $0.type == "function_call" }
            .map { item in
                FunctionCall(
                    callID: item.callID,
                    name: item.name,
                    arguments: item.arguments
                )
            } ?? []
    }

    private func hostedToolCalls(from response: OpenAIResponse) -> [HostedToolCall] {
        response.output?
            .filter { item in
                item.type.map(hostedToolCallTypes.contains) ?? false
            }
            .map { item in
                HostedToolCall(
                    id: item.id,
                    type: item.type,
                    status: item.status,
                    serverLabel: item.serverLabel,
                    approvalRequestID: item.approvalRequestID,
                    error: item.error,
                    name: item.name,
                    arguments: item.arguments,
                    result: item.result,
                    output: item.output
                )
            } ?? []
    }

    private var hostedToolCallTypes: Set<String> {
        [
            "image_generation_call",
            "mcp_call",
            "mcp_list_tools",
            "mcp_approval_request",
        ]
    }

    private func modelResponse(from response: OpenAIResponse) -> ModelResponse {
        ModelResponse(
            responseID: response.id,
            outputText: response.outputText,
            functionCalls: functionCalls(from: response),
            hostedToolCalls: hostedToolCalls(from: response),
            usage: usage(from: response.usage)
        )
    }

    private func modelResponse(from accumulator: OpenAIResponseStreamAccumulator) -> ModelResponse {
        ModelResponse(
            responseID: accumulator.completedResponse?.id,
            outputText: accumulator.outputText.isEmpty ? accumulator.completedResponse?.outputText : accumulator.outputText,
            functionCalls: accumulator.functionCalls.map { functionCall in
                FunctionCall(
                    callID: functionCall.callID,
                    name: functionCall.name,
                    arguments: functionCall.arguments
                )
            },
            hostedToolCalls: accumulator.completedResponse.map(hostedToolCalls(from:)) ?? [],
            usage: usage(from: accumulator.completedResponse?.usage)
        )
    }

    private func usage(from usage: OpenAIResponseUsage?) -> Usage {
        guard let usage else {
            return Usage()
        }

        return Usage(
            requests: 1,
            inputTokens: usage.inputTokens ?? 0,
            outputTokens: usage.outputTokens ?? 0,
            totalTokens: usage.totalTokens ?? 0
        )
    }
}

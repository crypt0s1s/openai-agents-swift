public actor Runner {
    public init() {}

    public func run<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        input: String,
        context: Context,
        maxTurns: Int = 10,
        previousResponseID: String? = nil
    ) async throws -> RunResult<Context, Output> {
        guard maxTurns >= 1 else {
            throw AgentError.maxTurnsExceeded
        }

        let contextWrapper = RunContext(context)
        var rawResponses: [ModelResponse] = []
        var newItems: [RunItem] = []
        var nextInput = ModelInput.text(input)
        var nextPreviousResponseID = previousResponseID
        let outputFormat = agent.outputSchema?.modelOutputFormat
        let runItemAgent = RunItemAgent(name: agent.name)

        for turn in 0..<maxTurns {
            let enabledTools = await enabledTools(from: agent.tools, contextWrapper: contextWrapper)
            let response = try await agent.model.getResponse(ModelRequest(
                systemInstructions: agent.instructions,
                input: nextInput,
                previousResponseID: nextPreviousResponseID,
                tools: enabledTools.map(modelTool),
                outputFormat: outputFormat
            ))
            rawResponses.append(response)

            if !response.functionCalls.isEmpty {
                guard turn < maxTurns - 1 else {
                    throw AgentError.maxTurnsExceeded
                }

                let outputs = try await invokeFunctionCalls(
                    response.functionCalls,
                    enabledTools: enabledTools,
                    contextWrapper: contextWrapper,
                    agent: runItemAgent,
                    responseID: response.responseID,
                    newItems: &newItems
                )
                nextInput = .functionCallOutputs(outputs)
                nextPreviousResponseID = response.responseID
                continue
            }

            guard let outputText = response.outputText, !outputText.isEmpty else {
                throw AgentError.missingFinalOutput
            }
            let finalOutput = try finalOutput(from: outputText, outputSchema: agent.outputSchema)
            newItems.append(.messageOutput(MessageOutputItem(
                agent: runItemAgent,
                text: outputText,
                responseID: response.responseID
            )))

            return RunResult(
                input: input,
                finalOutput: finalOutput,
                rawResponses: rawResponses,
                newItems: newItems,
                lastResponseID: response.responseID,
                lastAgent: agent,
                contextWrapper: contextWrapper
            )
        }

        throw AgentError.maxTurnsExceeded
    }

    private func finalOutput<Output: Sendable>(
        from outputText: String,
        outputSchema: OutputSchema<Output>?
    ) throws -> Output {
        guard let outputSchema else {
            guard let output = outputText as? Output else {
                throw AgentError.invalidFinalOutput(
                    rawOutput: outputText,
                    message: "Text output could not be returned as \(Output.self)"
                )
            }
            return output
        }

        do {
            return try outputSchema.parse(outputText)
        } catch {
            throw AgentError.invalidFinalOutput(
                rawOutput: outputText,
                message: String(describing: error)
            )
        }
    }

    private func enabledTools<Context: Sendable>(
        from tools: [FunctionTool<Context>],
        contextWrapper: RunContext<Context>
    ) async -> [FunctionTool<Context>] {
        var enabled: [FunctionTool<Context>] = []
        for tool in tools {
            if await tool.isEnabled(contextWrapper) {
                enabled.append(tool)
            }
        }
        return enabled
    }

    private func modelTool<Context: Sendable>(_ tool: FunctionTool<Context>) -> ModelTool {
        .function(
            name: tool.name,
            description: tool.description,
            parameters: tool.parameters,
            strict: tool.strict
        )
    }

    private func invokeFunctionCalls<Context: Sendable>(
        _ functionCalls: [FunctionCall],
        enabledTools: [FunctionTool<Context>],
        contextWrapper: RunContext<Context>,
        agent: RunItemAgent,
        responseID: String?,
        newItems: inout [RunItem]
    ) async throws -> [FunctionCallOutput] {
        var validatedCalls: [(callID: String, name: String, arguments: String, tool: FunctionTool<Context>)] = []
        for functionCall in functionCalls {
            guard
                let callID = nonEmpty(functionCall.callID),
                let name = nonEmpty(functionCall.name),
                let arguments = functionCall.arguments
            else {
                throw AgentError.malformedFunctionCall
            }
            guard let tool = enabledTools.first(where: { $0.name == name }) else {
                throw AgentError.unknownTool(name: name)
            }
            validatedCalls.append((callID: callID, name: name, arguments: arguments, tool: tool))
        }

        for call in validatedCalls {
            newItems.append(.toolCall(ToolCallItem(
                agent: agent,
                callID: call.callID,
                name: call.name,
                arguments: call.arguments,
                responseID: responseID
            )))
        }

        var outputs: [FunctionCallOutput] = []
        for call in validatedCalls {
            do {
                let output = try await call.tool.invoke(contextWrapper, call.arguments)
                outputs.append(FunctionCallOutput(callID: call.callID, output: output))
                newItems.append(.toolCallOutput(ToolCallOutputItem(
                    agent: agent,
                    callID: call.callID,
                    output: output
                )))
            } catch {
                throw AgentError.toolInvocationFailed(name: call.name)
            }
        }
        return outputs
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else {
            return nil
        }
        return value
    }
}

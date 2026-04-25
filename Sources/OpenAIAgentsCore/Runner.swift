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
        var nextInput = ModelInput.text(input)
        var nextPreviousResponseID = previousResponseID
        let outputFormat = agent.outputSchema?.modelOutputFormat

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
                    contextWrapper: contextWrapper
                )
                nextInput = .functionCallOutputs(outputs)
                nextPreviousResponseID = response.responseID
                continue
            }

            guard let outputText = response.outputText, !outputText.isEmpty else {
                throw AgentError.missingFinalOutput
            }
            let finalOutput = try finalOutput(from: outputText, outputSchema: agent.outputSchema)

            return RunResult(
                input: input,
                finalOutput: finalOutput,
                rawResponses: rawResponses,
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
        contextWrapper: RunContext<Context>
    ) async throws -> [FunctionCallOutput] {
        var outputs: [FunctionCallOutput] = []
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

            do {
                let output = try await tool.invoke(contextWrapper, arguments)
                outputs.append(FunctionCallOutput(callID: callID, output: output))
            } catch {
                throw AgentError.toolInvocationFailed(name: name)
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

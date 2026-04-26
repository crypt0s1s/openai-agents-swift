import Foundation

public actor Runner {
    private let tracing: TracingConfiguration

    public init(tracing: TracingConfiguration = .disabled) {
        self.tracing = tracing
    }

    public func runStreamed<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        input: String,
        context: Context,
        maxTurns: Int = 10,
        previousResponseID: String? = nil,
        conversationID: String? = nil,
        session: (any Session)? = nil,
        sessionSettings: SessionSettings? = nil,
        modelSettings: ModelSettings? = nil,
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: RunHooks<Context, Output>? = nil
    ) -> RunResultStream<Context, Output> {
        runStreamed(
            agent,
            modelInput: .text(input),
            compatibilityInput: input,
            context: context,
            maxTurns: maxTurns,
            previousResponseID: previousResponseID,
            conversationID: conversationID,
            session: session,
            sessionSettings: sessionSettings,
            modelSettings: modelSettings,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks
        )
    }

    public func runStreamed<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        input: [ModelInputItem],
        context: Context,
        maxTurns: Int = 10,
        previousResponseID: String? = nil,
        conversationID: String? = nil,
        session: (any Session)? = nil,
        sessionSettings: SessionSettings? = nil,
        modelSettings: ModelSettings? = nil,
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: RunHooks<Context, Output>? = nil
    ) -> RunResultStream<Context, Output> {
        runStreamed(
            agent,
            modelInput: .items(input),
            compatibilityInput: nil,
            context: context,
            maxTurns: maxTurns,
            previousResponseID: previousResponseID,
            conversationID: conversationID,
            session: session,
            sessionSettings: sessionSettings,
            modelSettings: modelSettings,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks
        )
    }

    public func runStreamed<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        input: [ModelInputContent],
        context: Context,
        maxTurns: Int = 10,
        previousResponseID: String? = nil,
        conversationID: String? = nil,
        session: (any Session)? = nil,
        sessionSettings: SessionSettings? = nil,
        modelSettings: ModelSettings? = nil,
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: RunHooks<Context, Output>? = nil
    ) -> RunResultStream<Context, Output> {
        runStreamed(
            agent,
            modelInput: .items([.contentMessage(role: "user", content: input)]),
            compatibilityInput: nil,
            context: context,
            maxTurns: maxTurns,
            previousResponseID: previousResponseID,
            conversationID: conversationID,
            session: session,
            sessionSettings: sessionSettings,
            modelSettings: modelSettings,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks
        )
    }

    private func runStreamed<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        modelInput: ModelInput,
        compatibilityInput: String?,
        context: Context,
        maxTurns: Int,
        previousResponseID: String?,
        conversationID: String?,
        session: (any Session)?,
        sessionSettings: SessionSettings?,
        modelSettings: ModelSettings?,
        inputGuardrails: [InputGuardrail<Context, Output>],
        outputGuardrails: [OutputGuardrail<Context, Output>],
        hooks: RunHooks<Context, Output>?
    ) -> RunResultStream<Context, Output> {
        let state = RunResultStreamState(currentAgent: agent)
        let currentInputItemsForSession = normalizedInputItems(from: modelInput)
        let stream = AsyncThrowingStream<RunStreamEvent<Context, Output>, Error> { continuation in
            let task = Task {
                do {
                    let result = try await self.runStreamedImpl(
                        agent,
                        modelInput: modelInput,
                        compatibilityInput: compatibilityInput,
                        context: context,
                        maxTurns: maxTurns,
                        previousResponseID: previousResponseID,
                        conversationID: conversationID,
                        session: session,
                        sessionSettings: sessionSettings,
                        modelSettings: modelSettings,
                        inputGuardrails: inputGuardrails,
                        outputGuardrails: outputGuardrails,
                        hooks: hooks,
                        state: state,
                        continuation: continuation
                    )
                    await state.complete(with: result)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }

        return RunResultStream(
            stream: stream,
            state: state,
            session: session,
            currentInputItemsForSession: currentInputItemsForSession
        )
    }

    public func run<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        input: String,
        context: Context,
        maxTurns: Int = 10,
        previousResponseID: String? = nil,
        conversationID: String? = nil,
        session: (any Session)? = nil,
        sessionSettings: SessionSettings? = nil,
        modelSettings: ModelSettings? = nil,
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: RunHooks<Context, Output>? = nil
    ) async throws -> RunResult<Context, Output> {
        try await run(
            agent,
            modelInput: .text(input),
            compatibilityInput: input,
            context: context,
            maxTurns: maxTurns,
            previousResponseID: previousResponseID,
            conversationID: conversationID,
            session: session,
            sessionSettings: sessionSettings,
            modelSettings: modelSettings,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks
        )
    }

    public func run<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        input: [ModelInputItem],
        context: Context,
        maxTurns: Int = 10,
        previousResponseID: String? = nil,
        conversationID: String? = nil,
        session: (any Session)? = nil,
        sessionSettings: SessionSettings? = nil,
        modelSettings: ModelSettings? = nil,
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: RunHooks<Context, Output>? = nil
    ) async throws -> RunResult<Context, Output> {
        try await run(
            agent,
            modelInput: .items(input),
            compatibilityInput: nil,
            context: context,
            maxTurns: maxTurns,
            previousResponseID: previousResponseID,
            conversationID: conversationID,
            session: session,
            sessionSettings: sessionSettings,
            modelSettings: modelSettings,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks
        )
    }

    public func run<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        input: [ModelInputContent],
        context: Context,
        maxTurns: Int = 10,
        previousResponseID: String? = nil,
        conversationID: String? = nil,
        session: (any Session)? = nil,
        sessionSettings: SessionSettings? = nil,
        modelSettings: ModelSettings? = nil,
        inputGuardrails: [InputGuardrail<Context, Output>] = [],
        outputGuardrails: [OutputGuardrail<Context, Output>] = [],
        hooks: RunHooks<Context, Output>? = nil
    ) async throws -> RunResult<Context, Output> {
        try await run(
            agent,
            modelInput: .items([.contentMessage(role: "user", content: input)]),
            compatibilityInput: nil,
            context: context,
            maxTurns: maxTurns,
            previousResponseID: previousResponseID,
            conversationID: conversationID,
            session: session,
            sessionSettings: sessionSettings,
            modelSettings: modelSettings,
            inputGuardrails: inputGuardrails,
            outputGuardrails: outputGuardrails,
            hooks: hooks
        )
    }

    private func run<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        modelInput: ModelInput,
        compatibilityInput: String?,
        context: Context,
        maxTurns: Int,
        previousResponseID: String?,
        conversationID: String?,
        session: (any Session)?,
        sessionSettings: SessionSettings?,
        modelSettings: ModelSettings?,
        inputGuardrails: [InputGuardrail<Context, Output>],
        outputGuardrails: [OutputGuardrail<Context, Output>],
        hooks: RunHooks<Context, Output>?
    ) async throws -> RunResult<Context, Output> {
        guard maxTurns >= 1 else {
            throw AgentError.maxTurnsExceeded
        }
        if session != nil, previousResponseID != nil {
            throw AgentError.invalidRunConfiguration(
                message: "Session and previousResponseID cannot be used together."
            )
        }
        if session != nil, conversationID != nil {
            throw AgentError.invalidRunConfiguration(
                message: "Session and conversationID cannot be used together."
            )
        }

        var trace = await startTrace(name: agent.name)
        var taskSpan = await startSpan(
            trace: trace,
            parentID: nil,
            data: .task(TaskSpanData(
                input: tracing.includeSensitiveData ? guardrailInputText(from: modelInput) : nil
            ))
        )
        var taskUsage = Usage()
        do {
            let result = try await runValidated(
                agent,
                modelInput: modelInput,
                compatibilityInput: compatibilityInput,
                context: context,
                maxTurns: maxTurns,
                previousResponseID: previousResponseID,
                conversationID: conversationID,
                session: session,
                sessionSettings: sessionSettings,
                modelSettings: modelSettings,
                inputGuardrails: inputGuardrails,
                outputGuardrails: outputGuardrails,
                hooks: hooks,
                trace: trace,
                taskSpan: taskSpan,
                taskUsage: &taskUsage
            )
            taskSpan.data = .task(TaskSpanData(
                usage: taskUsage,
                input: tracing.includeSensitiveData ? guardrailInputText(from: modelInput) : nil,
                finalOutput: tracing.includeSensitiveData ? String(describing: result.finalOutput) : nil
            ))
            taskSpan = await endSpan(taskSpan)
            trace = await endTrace(trace)
            return result
        } catch {
            let spanError = SpanError(error)
            taskSpan.error = spanError
            taskSpan.data.usage = taskUsage
            _ = await endSpan(taskSpan)
            trace.error = spanError
            _ = await endTrace(trace)
            throw error
        }
    }

    private func runValidated<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        modelInput: ModelInput,
        compatibilityInput: String?,
        context: Context,
        maxTurns: Int,
        previousResponseID: String?,
        conversationID: String?,
        session: (any Session)?,
        sessionSettings: SessionSettings?,
        modelSettings: ModelSettings?,
        inputGuardrails: [InputGuardrail<Context, Output>],
        outputGuardrails: [OutputGuardrail<Context, Output>],
        hooks: RunHooks<Context, Output>?,
        trace: Trace,
        taskSpan: Span,
        taskUsage: inout Usage
    ) async throws -> RunResult<Context, Output> {
        let currentInputItemsForSession = normalizedInputItems(from: modelInput)
        let sessionHistory = try await session?.getItems(limit: sessionSettings?.limit) ?? []
        let preparedModelInput: ModelInput = session == nil ? modelInput : .items(sessionHistory + currentInputItemsForSession)
        let normalizedPreparedInputItems = normalizedInputItems(from: preparedModelInput)
        var contextWrapper = RunContext(context)
        let inputGuardrailResults: [InputGuardrailResult]
        do {
            inputGuardrailResults = try await runInputGuardrails(
                agent.inputGuardrails + inputGuardrails,
                contextWrapper: contextWrapper,
                agent: agent,
                input: guardrailInputText(from: modelInput),
                trace: trace,
                parentID: taskSpan.id
            )
        } catch let error as InputGuardrailTripwireTriggered {
            try await session?.addItems(currentInputItemsForSession)
            throw error
        }
        var rawResponses: [ModelResponse] = []
        var newItems: [RunItem] = []
        var nextInput = preparedModelInput
        var nextPreviousResponseID = previousResponseID
        var currentAgent = agent
        var agentsWithResettableToolUse: Set<UUID> = []
        var toolInputGuardrailResults: [ToolInputGuardrailResult] = []
        var toolOutputGuardrailResults: [ToolOutputGuardrailResult] = []
        var agentSpan: Span?

        for turn in 0..<maxTurns {
            var turnUsage = Usage()
            var turnSpan: Span?
            do {
            let outputFormat = currentAgent.outputSchema?.modelOutputFormat
            let runItemAgent = RunItemAgent(name: currentAgent.name)
            let currentTurnInputItems = normalizedInputItems(from: nextInput)
            try await callAgentStartHooks(hooks, contextWrapper: contextWrapper, agent: currentAgent, input: currentTurnInputItems)
            let functionTools = functionTools(from: currentAgent.tools)
            let hostedFileSearchTools = fileSearchTools(from: currentAgent.tools)
            let hostedWebSearchTools = webSearchTools(from: currentAgent.tools)
            let hostedCodeInterpreterTools = codeInterpreterTools(from: currentAgent.tools)
            let hostedImageGenerationTools = imageGenerationTools(from: currentAgent.tools)
            let hostedMCPTools = mcpTools(from: currentAgent.tools)
            let enabledTools = await enabledTools(from: functionTools, contextWrapper: contextWrapper)
            let enabledHandoffs = await enabledHandoffs(
                from: currentAgent.handoffs,
                currentAgent: currentAgent,
                contextWrapper: contextWrapper
            )
            if agentSpan == nil {
                agentSpan = await startSpan(
                    trace: trace,
                    parentID: taskSpan.id,
                    data: .agent(AgentSpanData(
                        name: currentAgent.name,
                        tools: enabledTools.map(\.name),
                        handoffs: enabledHandoffs.map(\.agentName),
                        outputType: currentAgent.outputSchema == nil ? nil : String(describing: Output.self)
                    ))
                )
            }
            turnSpan = await startSpan(
                trace: trace,
                parentID: agentSpan?.id,
                data: .turn(TurnSpanData(
                    index: turn,
                    agentName: currentAgent.name,
                    input: tracing.includeSensitiveData ? guardrailInputText(from: nextInput) : nil
                ))
            )
            let modelSettings = effectiveModelSettings(
                for: currentAgent,
                overriding: modelSettings,
                agentsWithResettableToolUse: agentsWithResettableToolUse
            )
            let systemInstructions = try await currentAgent.instructionResolver.resolve(
                context: contextWrapper,
                agent: currentAgent
            )
            let prompt = try await currentAgent.promptResolver.resolve(
                context: contextWrapper,
                agent: currentAgent
            )
            let request = ModelRequest(
                systemInstructions: systemInstructions,
                prompt: prompt,
                input: nextInput,
                previousResponseID: nextPreviousResponseID,
                conversationID: conversationID,
                tools: enabledTools.map(modelTool)
                    + hostedFileSearchTools.map(modelTool)
                    + hostedWebSearchTools.map(modelTool)
                    + hostedCodeInterpreterTools.map(modelTool)
                    + hostedImageGenerationTools.map(modelTool)
                    + hostedMCPTools.map(modelTool)
                    + enabledHandoffs.map(modelTool),
                include: modelRequestInclude(
                    from: hostedFileSearchTools,
                    webSearchTools: hostedWebSearchTools
                ),
                outputFormat: outputFormat,
                modelSettings: modelSettings
            )
            try await callLLMStartHooks(hooks, contextWrapper: contextWrapper, agent: currentAgent, request: request)
            var responseSpan = await startSpan(
                trace: trace,
                parentID: turnSpan?.id,
                data: .response(ResponseSpanData())
            )
            let response: ModelResponse
            do {
                response = try await currentAgent.model.getResponse(request)
                responseSpan.data = .response(ResponseSpanData(
                    responseID: response.responseID,
                    usage: tracingUsage(from: response.usage),
                    outputText: tracing.includeSensitiveData ? response.outputText : nil
                ))
                responseSpan = await endSpan(responseSpan)
            } catch {
                responseSpan.error = SpanError(error)
                _ = await endSpan(responseSpan)
                throw error
            }
            try await callLLMEndHooks(hooks, contextWrapper: contextWrapper, agent: currentAgent, response: response)
            rawResponses.append(response)
            contextWrapper.usage.add(response.usage)
            turnUsage.add(response.usage)
            taskUsage.add(response.usage)

            appendHostedToolCalls(
                response.hostedToolCalls,
                agent: runItemAgent,
                responseID: response.responseID,
                newItems: &newItems
            )

            if !response.functionCalls.isEmpty {
                let result = try await invokeFunctionCalls(
                    response.functionCalls,
                    enabledTools: enabledTools,
                    enabledHandoffs: enabledHandoffs,
                    contextWrapper: contextWrapper,
                    currentAgent: currentAgent,
                    hooks: hooks,
                    agent: runItemAgent,
                    responseID: response.responseID,
                    newItems: &newItems,
                    toolInputGuardrailResults: &toolInputGuardrailResults,
                    toolOutputGuardrailResults: &toolOutputGuardrailResults,
                    trace: trace,
                    turnSpan: turnSpan
                )
                if result.usedResettableTool {
                    agentsWithResettableToolUse.insert(currentAgent.identity)
                }
                if let targetAgent = result.targetAgent {
                    if let openAgentSpan = agentSpan {
                        agentSpan = await endSpan(openAgentSpan)
                    }
                    agentSpan = nil
                    currentAgent = targetAgent
                }
                if
                    result.targetAgent == nil,
                    let outputText = finalToolOutput(
                        behavior: currentAgent.toolUseBehavior,
                        executedToolOutputs: result.executedToolOutputs
                    )
                {
                    let finalOutput = try finalOutput(from: outputText, outputSchema: currentAgent.outputSchema)
                    let outputGuardrailResults = try await runOutputGuardrails(
                        currentAgent.outputGuardrails + outputGuardrails,
                        contextWrapper: contextWrapper,
                        agent: currentAgent,
                        output: finalOutput,
                        trace: trace,
                        parentID: turnSpan?.id
                    )
                    try await callAgentEndHooks(hooks, contextWrapper: contextWrapper, agent: currentAgent, output: finalOutput)
                    let result = RunResult(
                        input: compatibilityInput,
                        modelInput: preparedModelInput,
                        finalOutput: finalOutput,
                        rawResponses: rawResponses,
                        newItems: newItems,
                        lastResponseID: response.responseID,
                        lastAgent: currentAgent,
                        contextWrapper: contextWrapper,
                        inputGuardrailResults: inputGuardrailResults,
                        outputGuardrailResults: outputGuardrailResults,
                        toolInputGuardrailResults: toolInputGuardrailResults,
                        toolOutputGuardrailResults: toolOutputGuardrailResults
                    )
                    try await session?.addItems(currentInputItemsForSession + result.output)
                    turnSpan?.data.usage = turnUsage
                    if let openTurnSpan = turnSpan {
                        _ = await endSpan(openTurnSpan)
                    }
                    if let openAgentSpan = agentSpan {
                        agentSpan = await endSpan(openAgentSpan)
                    }
                    return result
                }
                guard turn < maxTurns - 1 else {
                    throw AgentError.maxTurnsExceeded
                }
                (nextInput, nextPreviousResponseID) = nextTurnInput(
                    originalInputItems: normalizedPreparedInputItems,
                    newItems: newItems,
                    outputs: result.outputs,
                    responseID: response.responseID
                )
                turnSpan?.data.usage = turnUsage
                if let openTurnSpan = turnSpan {
                    _ = await endSpan(openTurnSpan)
                }
                continue
            }

            guard let outputText = response.outputText, !outputText.isEmpty else {
                throw AgentError.missingFinalOutput
            }
            let finalOutput = try finalOutput(from: outputText, outputSchema: currentAgent.outputSchema)
            let outputGuardrailResults = try await runOutputGuardrails(
                currentAgent.outputGuardrails + outputGuardrails,
                contextWrapper: contextWrapper,
                agent: currentAgent,
                output: finalOutput,
                trace: trace,
                parentID: turnSpan?.id
            )
            try await callAgentEndHooks(hooks, contextWrapper: contextWrapper, agent: currentAgent, output: finalOutput)
            newItems.append(.messageOutput(MessageOutputItem(
                agent: runItemAgent,
                text: outputText,
                responseID: response.responseID
            )))

            let result = RunResult(
                input: compatibilityInput,
                modelInput: preparedModelInput,
                finalOutput: finalOutput,
                rawResponses: rawResponses,
                newItems: newItems,
                lastResponseID: response.responseID,
                lastAgent: currentAgent,
                contextWrapper: contextWrapper,
                inputGuardrailResults: inputGuardrailResults,
                outputGuardrailResults: outputGuardrailResults,
                toolInputGuardrailResults: toolInputGuardrailResults,
                toolOutputGuardrailResults: toolOutputGuardrailResults
            )
            try await session?.addItems(currentInputItemsForSession + result.output)
            turnSpan?.data.usage = turnUsage
            if let openTurnSpan = turnSpan {
                _ = await endSpan(openTurnSpan)
            }
            if let openAgentSpan = agentSpan {
                agentSpan = await endSpan(openAgentSpan)
            }
            return result
            } catch {
                if var openTurnSpan = turnSpan {
                    openTurnSpan.error = SpanError(error)
                    openTurnSpan.data.usage = turnUsage
                    _ = await endSpan(openTurnSpan)
                }
                if var openAgentSpan = agentSpan {
                    openAgentSpan.error = SpanError(error)
                    _ = await endSpan(openAgentSpan)
                }
                throw error
            }
        }

        throw AgentError.maxTurnsExceeded
    }

    private func runStreamedImpl<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        modelInput: ModelInput,
        compatibilityInput: String?,
        context: Context,
        maxTurns: Int,
        previousResponseID: String?,
        conversationID: String?,
        session: (any Session)?,
        sessionSettings: SessionSettings?,
        modelSettings: ModelSettings?,
        inputGuardrails: [InputGuardrail<Context, Output>],
        outputGuardrails: [OutputGuardrail<Context, Output>],
        hooks: RunHooks<Context, Output>?,
        state: RunResultStreamState<Context, Output>,
        continuation: AsyncThrowingStream<RunStreamEvent<Context, Output>, Error>.Continuation
    ) async throws -> RunResult<Context, Output> {
        guard maxTurns >= 1 else {
            throw AgentError.maxTurnsExceeded
        }
        if session != nil, previousResponseID != nil {
            throw AgentError.invalidRunConfiguration(
                message: "Session and previousResponseID cannot be used together."
            )
        }
        if session != nil, conversationID != nil {
            throw AgentError.invalidRunConfiguration(
                message: "Session and conversationID cannot be used together."
            )
        }

        var trace = await startTrace(name: agent.name)
        var taskSpan = await startSpan(
            trace: trace,
            parentID: nil,
            data: .task(TaskSpanData(
                input: tracing.includeSensitiveData ? guardrailInputText(from: modelInput) : nil
            ))
        )
        var taskUsage = Usage()
        do {
            let result = try await runStreamedValidated(
                agent,
                modelInput: modelInput,
                compatibilityInput: compatibilityInput,
                context: context,
                maxTurns: maxTurns,
                previousResponseID: previousResponseID,
                conversationID: conversationID,
                session: session,
                sessionSettings: sessionSettings,
                modelSettings: modelSettings,
                inputGuardrails: inputGuardrails,
                outputGuardrails: outputGuardrails,
                hooks: hooks,
                state: state,
                continuation: continuation,
                trace: trace,
                taskSpan: taskSpan,
                taskUsage: &taskUsage
            )
            taskSpan.data = .task(TaskSpanData(
                usage: taskUsage,
                input: tracing.includeSensitiveData ? guardrailInputText(from: modelInput) : nil,
                finalOutput: tracing.includeSensitiveData ? String(describing: result.finalOutput) : nil
            ))
            taskSpan = await endSpan(taskSpan)
            trace = await endTrace(trace)
            return result
        } catch {
            let spanError = SpanError(error)
            taskSpan.error = spanError
            taskSpan.data.usage = taskUsage
            _ = await endSpan(taskSpan)
            trace.error = spanError
            _ = await endTrace(trace)
            throw error
        }
    }

    private func runStreamedValidated<Context: Sendable, Output: Sendable>(
        _ agent: Agent<Context, Output>,
        modelInput: ModelInput,
        compatibilityInput: String?,
        context: Context,
        maxTurns: Int,
        previousResponseID: String?,
        conversationID: String?,
        session: (any Session)?,
        sessionSettings: SessionSettings?,
        modelSettings: ModelSettings?,
        inputGuardrails: [InputGuardrail<Context, Output>],
        outputGuardrails: [OutputGuardrail<Context, Output>],
        hooks: RunHooks<Context, Output>?,
        state: RunResultStreamState<Context, Output>,
        continuation: AsyncThrowingStream<RunStreamEvent<Context, Output>, Error>.Continuation,
        trace: Trace,
        taskSpan: Span,
        taskUsage: inout Usage
    ) async throws -> RunResult<Context, Output> {
        let currentInputItemsForSession = normalizedInputItems(from: modelInput)
        let sessionHistory = try await session?.getItems(limit: sessionSettings?.limit) ?? []
        let preparedModelInput: ModelInput = session == nil ? modelInput : .items(sessionHistory + currentInputItemsForSession)
        let normalizedPreparedInputItems = normalizedInputItems(from: preparedModelInput)
        var contextWrapper = RunContext(context)
        let inputGuardrailResults: [InputGuardrailResult]
        do {
            inputGuardrailResults = try await runInputGuardrails(
                agent.inputGuardrails + inputGuardrails,
                contextWrapper: contextWrapper,
                agent: agent,
                input: guardrailInputText(from: modelInput),
                trace: trace,
                parentID: taskSpan.id
            )
        } catch let error as InputGuardrailTripwireTriggered {
            try await session?.addItems(currentInputItemsForSession)
            throw error
        }
        var rawResponses: [ModelResponse] = []
        var newItems: [RunItem] = []
        var nextInput = preparedModelInput
        var nextPreviousResponseID = previousResponseID
        var currentAgent = agent
        var agentsWithResettableToolUse: Set<UUID> = []
        var toolInputGuardrailResults: [ToolInputGuardrailResult] = []
        var toolOutputGuardrailResults: [ToolOutputGuardrailResult] = []
        var agentSpan: Span?

        for turn in 0..<maxTurns {
            var turnUsage = Usage()
            var turnSpan: Span?
            do {
            let outputFormat = currentAgent.outputSchema?.modelOutputFormat
            let runItemAgent = RunItemAgent(name: currentAgent.name)
            let currentTurnInputItems = normalizedInputItems(from: nextInput)
            try await callAgentStartHooks(hooks, contextWrapper: contextWrapper, agent: currentAgent, input: currentTurnInputItems)
            let functionTools = functionTools(from: currentAgent.tools)
            let hostedFileSearchTools = fileSearchTools(from: currentAgent.tools)
            let hostedWebSearchTools = webSearchTools(from: currentAgent.tools)
            let hostedCodeInterpreterTools = codeInterpreterTools(from: currentAgent.tools)
            let hostedImageGenerationTools = imageGenerationTools(from: currentAgent.tools)
            let hostedMCPTools = mcpTools(from: currentAgent.tools)
            let enabledTools = await enabledTools(from: functionTools, contextWrapper: contextWrapper)
            let enabledHandoffs = await enabledHandoffs(
                from: currentAgent.handoffs,
                currentAgent: currentAgent,
                contextWrapper: contextWrapper
            )
            if agentSpan == nil {
                agentSpan = await startSpan(
                    trace: trace,
                    parentID: taskSpan.id,
                    data: .agent(AgentSpanData(
                        name: currentAgent.name,
                        tools: enabledTools.map(\.name),
                        handoffs: enabledHandoffs.map(\.agentName),
                        outputType: currentAgent.outputSchema == nil ? nil : String(describing: Output.self)
                    ))
                )
            }
            turnSpan = await startSpan(
                trace: trace,
                parentID: agentSpan?.id,
                data: .turn(TurnSpanData(
                    index: turn,
                    agentName: currentAgent.name,
                    input: tracing.includeSensitiveData ? guardrailInputText(from: nextInput) : nil
                ))
            )
            let modelSettings = effectiveModelSettings(
                for: currentAgent,
                overriding: modelSettings,
                agentsWithResettableToolUse: agentsWithResettableToolUse
            )
            let systemInstructions = try await currentAgent.instructionResolver.resolve(
                context: contextWrapper,
                agent: currentAgent
            )
            let prompt = try await currentAgent.promptResolver.resolve(
                context: contextWrapper,
                agent: currentAgent
            )
            let request = ModelRequest(
                systemInstructions: systemInstructions,
                prompt: prompt,
                input: nextInput,
                previousResponseID: nextPreviousResponseID,
                conversationID: conversationID,
                tools: enabledTools.map(modelTool)
                    + hostedFileSearchTools.map(modelTool)
                    + hostedWebSearchTools.map(modelTool)
                    + hostedCodeInterpreterTools.map(modelTool)
                    + hostedImageGenerationTools.map(modelTool)
                    + hostedMCPTools.map(modelTool)
                    + enabledHandoffs.map(modelTool),
                include: modelRequestInclude(
                    from: hostedFileSearchTools,
                    webSearchTools: hostedWebSearchTools
                ),
                outputFormat: outputFormat,
                modelSettings: modelSettings
            )
            try await callLLMStartHooks(hooks, contextWrapper: contextWrapper, agent: currentAgent, request: request)
            var responseSpan = await startSpan(
                trace: trace,
                parentID: turnSpan?.id,
                data: .response(ResponseSpanData())
            )
            let response: ModelResponse
            do {
                response = try await streamedResponse(
                    from: currentAgent.model,
                    request: request,
                    continuation: continuation
                )
                responseSpan.data = .response(ResponseSpanData(
                    responseID: response.responseID,
                    usage: tracingUsage(from: response.usage),
                    outputText: tracing.includeSensitiveData ? response.outputText : nil
                ))
                responseSpan = await endSpan(responseSpan)
            } catch {
                responseSpan.error = SpanError(error)
                _ = await endSpan(responseSpan)
                throw error
            }
            try await callLLMEndHooks(hooks, contextWrapper: contextWrapper, agent: currentAgent, response: response)
            rawResponses.append(response)
            contextWrapper.usage.add(response.usage)
            turnUsage.add(response.usage)
            taskUsage.add(response.usage)

            appendHostedToolCalls(
                response.hostedToolCalls,
                agent: runItemAgent,
                responseID: response.responseID,
                newItems: &newItems
            ) { item in
                continuation.yield(.runItemStreamEvent(RunItemStreamEvent(
                    name: self.streamEventName(for: item),
                    item: item
                )))
            }

            if !response.functionCalls.isEmpty {
                let result = try await invokeFunctionCalls(
                    response.functionCalls,
                    enabledTools: enabledTools,
                    enabledHandoffs: enabledHandoffs,
                    contextWrapper: contextWrapper,
                    currentAgent: currentAgent,
                    hooks: hooks,
                    agent: runItemAgent,
                    responseID: response.responseID,
                    newItems: &newItems,
                    toolInputGuardrailResults: &toolInputGuardrailResults,
                    toolOutputGuardrailResults: &toolOutputGuardrailResults,
                    trace: trace,
                    turnSpan: turnSpan
                ) { item in
                    continuation.yield(.runItemStreamEvent(RunItemStreamEvent(
                        name: self.streamEventName(for: item),
                        item: item
                    )))
                }
                if result.usedResettableTool {
                    agentsWithResettableToolUse.insert(currentAgent.identity)
                }
                if let targetAgent = result.targetAgent {
                    if let openAgentSpan = agentSpan {
                        agentSpan = await endSpan(openAgentSpan)
                    }
                    agentSpan = nil
                    currentAgent = targetAgent
                    await state.setCurrentAgent(targetAgent)
                    continuation.yield(.agentUpdatedStreamEvent(targetAgent))
                }
                if
                    result.targetAgent == nil,
                    let outputText = finalToolOutput(
                        behavior: currentAgent.toolUseBehavior,
                        executedToolOutputs: result.executedToolOutputs
                    )
                {
                    let finalOutput = try finalOutput(from: outputText, outputSchema: currentAgent.outputSchema)
                    let outputGuardrailResults = try await runOutputGuardrails(
                        currentAgent.outputGuardrails + outputGuardrails,
                        contextWrapper: contextWrapper,
                        agent: currentAgent,
                        output: finalOutput,
                        trace: trace,
                        parentID: turnSpan?.id
                    )
                    try await callAgentEndHooks(hooks, contextWrapper: contextWrapper, agent: currentAgent, output: finalOutput)
                    let result = RunResult(
                        input: compatibilityInput,
                        modelInput: preparedModelInput,
                        finalOutput: finalOutput,
                        rawResponses: rawResponses,
                        newItems: newItems,
                        lastResponseID: response.responseID,
                        lastAgent: currentAgent,
                        contextWrapper: contextWrapper,
                        inputGuardrailResults: inputGuardrailResults,
                        outputGuardrailResults: outputGuardrailResults,
                        toolInputGuardrailResults: toolInputGuardrailResults,
                        toolOutputGuardrailResults: toolOutputGuardrailResults
                    )
                    turnSpan?.data.usage = turnUsage
                    if let openTurnSpan = turnSpan {
                        _ = await endSpan(openTurnSpan)
                    }
                    if let openAgentSpan = agentSpan {
                        agentSpan = await endSpan(openAgentSpan)
                    }
                    return result
                }
                guard turn < maxTurns - 1 else {
                    throw AgentError.maxTurnsExceeded
                }
                (nextInput, nextPreviousResponseID) = nextTurnInput(
                    originalInputItems: normalizedPreparedInputItems,
                    newItems: newItems,
                    outputs: result.outputs,
                    responseID: response.responseID
                )
                turnSpan?.data.usage = turnUsage
                if let openTurnSpan = turnSpan {
                    _ = await endSpan(openTurnSpan)
                }
                continue
            }

            guard let outputText = response.outputText, !outputText.isEmpty else {
                throw AgentError.missingFinalOutput
            }
            let finalOutput = try finalOutput(from: outputText, outputSchema: currentAgent.outputSchema)
            let outputGuardrailResults = try await runOutputGuardrails(
                currentAgent.outputGuardrails + outputGuardrails,
                contextWrapper: contextWrapper,
                agent: currentAgent,
                output: finalOutput,
                trace: trace,
                parentID: turnSpan?.id
            )
            try await callAgentEndHooks(hooks, contextWrapper: contextWrapper, agent: currentAgent, output: finalOutput)
            let item = RunItem.messageOutput(MessageOutputItem(
                agent: runItemAgent,
                text: outputText,
                responseID: response.responseID
            ))
            newItems.append(item)
            continuation.yield(.runItemStreamEvent(RunItemStreamEvent(
                name: .messageOutputCreated,
                item: item
            )))

            let result = RunResult(
                input: compatibilityInput,
                modelInput: preparedModelInput,
                finalOutput: finalOutput,
                rawResponses: rawResponses,
                newItems: newItems,
                lastResponseID: response.responseID,
                lastAgent: currentAgent,
                contextWrapper: contextWrapper,
                inputGuardrailResults: inputGuardrailResults,
                outputGuardrailResults: outputGuardrailResults,
                toolInputGuardrailResults: toolInputGuardrailResults,
                toolOutputGuardrailResults: toolOutputGuardrailResults
            )
            turnSpan?.data.usage = turnUsage
            if let openTurnSpan = turnSpan {
                _ = await endSpan(openTurnSpan)
            }
            if let openAgentSpan = agentSpan {
                agentSpan = await endSpan(openAgentSpan)
            }
            return result
            } catch {
                if var openTurnSpan = turnSpan {
                    openTurnSpan.error = SpanError(error)
                    openTurnSpan.data.usage = turnUsage
                    _ = await endSpan(openTurnSpan)
                }
                if var openAgentSpan = agentSpan {
                    openAgentSpan.error = SpanError(error)
                    _ = await endSpan(openAgentSpan)
                }
                throw error
            }
        }

        throw AgentError.maxTurnsExceeded
    }

    private func streamedResponse<Context: Sendable, Output: Sendable>(
        from model: any Model,
        request: ModelRequest,
        continuation: AsyncThrowingStream<RunStreamEvent<Context, Output>, Error>.Continuation
    ) async throws -> ModelResponse {
        var completedResponse: ModelResponse?
        for try await event in model.streamResponse(request) {
            continuation.yield(.rawModelStreamEvent(event))
            if case let .completed(response) = event {
                completedResponse = response
            }
        }

        guard let completedResponse else {
            throw AgentError.missingFinalOutput
        }
        return completedResponse
    }

    private func runInputGuardrails<Context: Sendable, Output: Sendable>(
        _ guardrails: [InputGuardrail<Context, Output>],
        contextWrapper: RunContext<Context>,
        agent: Agent<Context, Output>,
        input: String,
        trace: Trace,
        parentID: String?
    ) async throws -> [InputGuardrailResult] {
        var results: [InputGuardrailResult] = []
        for guardrail in guardrails {
            let metadata = GuardrailMetadata(kind: .input, name: guardrail.name)
            var guardrailSpan = await startSpan(
                trace: trace,
                parentID: parentID,
                data: .guardrail(GuardrailSpanData(name: guardrail.name, kind: .input))
            )
            let output: GuardrailFunctionOutput
            do {
                output = try await guardrail.execute(contextWrapper, agent, input)
            } catch {
                let executionError = GuardrailExecutionFailed(guardrail: metadata, message: String(describing: error))
                guardrailSpan.error = SpanError(executionError)
                _ = await endSpan(guardrailSpan)
                throw executionError
            }
            let result = InputGuardrailResult(guardrail: metadata, output: output)
            results.append(result)
            guardrailSpan.data = .guardrail(GuardrailSpanData(
                name: guardrail.name,
                kind: .input,
                triggered: output.tripwireTriggered
            ))
            if output.tripwireTriggered {
                let tripwireError = InputGuardrailTripwireTriggered(result: result)
                guardrailSpan.error = SpanError(tripwireError)
                _ = await endSpan(guardrailSpan)
                throw tripwireError
            }
            guardrailSpan = await endSpan(guardrailSpan)
        }
        return results
    }

    private func runOutputGuardrails<Context: Sendable, Output: Sendable>(
        _ guardrails: [OutputGuardrail<Context, Output>],
        contextWrapper: RunContext<Context>,
        agent: Agent<Context, Output>,
        output: Output,
        trace: Trace,
        parentID: String?
    ) async throws -> [OutputGuardrailResult<Output>] {
        var results: [OutputGuardrailResult<Output>] = []
        for guardrail in guardrails {
            let metadata = GuardrailMetadata(kind: .output, name: guardrail.name)
            var guardrailSpan = await startSpan(
                trace: trace,
                parentID: parentID,
                data: .guardrail(GuardrailSpanData(name: guardrail.name, kind: .output))
            )
            let guardrailOutput: GuardrailFunctionOutput
            do {
                guardrailOutput = try await guardrail.execute(contextWrapper, agent, output)
            } catch {
                let executionError = GuardrailExecutionFailed(guardrail: metadata, message: String(describing: error))
                guardrailSpan.error = SpanError(executionError)
                _ = await endSpan(guardrailSpan)
                throw executionError
            }
            let result = OutputGuardrailResult(
                guardrail: metadata,
                agent: RunItemAgent(name: agent.name),
                agentOutput: output,
                output: guardrailOutput
            )
            results.append(result)
            guardrailSpan.data = .guardrail(GuardrailSpanData(
                name: guardrail.name,
                kind: .output,
                triggered: guardrailOutput.tripwireTriggered
            ))
            if guardrailOutput.tripwireTriggered {
                let tripwireError = OutputGuardrailTripwireTriggered(result: result)
                guardrailSpan.error = SpanError(tripwireError)
                _ = await endSpan(guardrailSpan)
                throw tripwireError
            }
            guardrailSpan = await endSpan(guardrailSpan)
        }
        return results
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

    private func finalToolOutput(
        behavior: ToolUseBehavior,
        executedToolOutputs: [ExecutedToolOutput]
    ) -> String? {
        switch behavior {
        case .runLLMAgain:
            nil
        case .stopOnFirstTool:
            executedToolOutputs.first?.output
        case let .stopAtToolNames(names):
            executedToolOutputs.first { names.contains($0.toolName) }?.output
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

    private func functionTools<Context: Sendable>(from tools: [AgentTool<Context>]) -> [FunctionTool<Context>] {
        tools.compactMap { tool in
            guard case let .function(functionTool) = tool else {
                return nil
            }
            return functionTool
        }
    }

    private func fileSearchTools<Context: Sendable>(from tools: [AgentTool<Context>]) -> [FileSearchTool] {
        tools.compactMap { tool in
            guard case let .fileSearch(fileSearchTool) = tool else {
                return nil
            }
            return fileSearchTool
        }
    }

    private func webSearchTools<Context: Sendable>(from tools: [AgentTool<Context>]) -> [WebSearchTool] {
        tools.compactMap { tool in
            guard case let .webSearch(webSearchTool) = tool else {
                return nil
            }
            return webSearchTool
        }
    }

    private func codeInterpreterTools<Context: Sendable>(from tools: [AgentTool<Context>]) -> [CodeInterpreterTool] {
        tools.compactMap { tool in
            guard case let .codeInterpreter(codeInterpreterTool) = tool else {
                return nil
            }
            return codeInterpreterTool
        }
    }

    private func imageGenerationTools<Context: Sendable>(from tools: [AgentTool<Context>]) -> [ImageGenerationTool] {
        tools.compactMap { tool in
            guard case let .imageGeneration(imageGenerationTool) = tool else {
                return nil
            }
            return imageGenerationTool
        }
    }

    private func mcpTools<Context: Sendable>(from tools: [AgentTool<Context>]) -> [MCPTool] {
        tools.compactMap { tool in
            guard case let .mcp(mcpTool) = tool else {
                return nil
            }
            return mcpTool
        }
    }

    private func modelRequestInclude(
        from fileSearchTools: [FileSearchTool],
        webSearchTools: [WebSearchTool]
    ) -> [ModelRequestInclude] {
        var include: [ModelRequestInclude] = []
        if fileSearchTools.contains(where: \.includeSearchResults) {
            include.append(.fileSearchResults)
        }
        if webSearchTools.contains(where: \.includeSources) {
            include.append(.webSearchActionSources)
        }
        return include
    }

    private func effectiveModelSettings<Context: Sendable, Output: Sendable>(
        for agent: Agent<Context, Output>,
        overriding runModelSettings: ModelSettings?,
        agentsWithResettableToolUse: Set<UUID> = []
    ) -> ModelSettings {
        var settings = (agent.modelSettings ?? ModelSettings()).resolved(overriding: runModelSettings)
        guard
            agent.resetToolChoice,
            agentsWithResettableToolUse.contains(agent.identity),
            settings.toolChoice != nil,
            settings.toolChoice != ModelToolChoice.none
        else {
            return settings
        }
        settings.toolChoice = nil
        return settings
    }

    private func modelTool<Context: Sendable>(_ tool: FunctionTool<Context>) -> ModelTool {
        .function(
            name: tool.name,
            description: tool.description,
            parameters: tool.parameters,
            strict: tool.strict
        )
    }

    private func modelTool(_ tool: FileSearchTool) -> ModelTool {
        .fileSearch(tool)
    }

    private func modelTool(_ tool: WebSearchTool) -> ModelTool {
        .webSearch(tool)
    }

    private func modelTool(_ tool: CodeInterpreterTool) -> ModelTool {
        .codeInterpreter(tool)
    }

    private func modelTool(_ tool: ImageGenerationTool) -> ModelTool {
        .imageGeneration(tool)
    }

    private func modelTool(_ tool: MCPTool) -> ModelTool {
        .mcp(tool)
    }

    private func enabledHandoffs<Context: Sendable, Output: Sendable>(
        from handoffs: [Handoff<Context, Output>],
        currentAgent: Agent<Context, Output>,
        contextWrapper: RunContext<Context>
    ) async -> [Handoff<Context, Output>] {
        var enabled: [Handoff<Context, Output>] = []
        for handoff in handoffs {
            if await handoff.isEnabled(contextWrapper, currentAgent) {
                enabled.append(handoff)
            }
        }
        return enabled
    }

    private func modelTool<Context: Sendable, Output: Sendable>(_ handoff: Handoff<Context, Output>) -> ModelTool {
        .function(
            name: handoff.toolName,
            description: handoff.toolDescription,
            parameters: handoff.inputSchema,
            strict: handoff.strict
        )
    }

    private struct FunctionCallInvocationResult<Context: Sendable, Output: Sendable>: Sendable {
        let outputs: [FunctionCallOutput]
        let executedToolOutputs: [ExecutedToolOutput]
        let targetAgent: Agent<Context, Output>?
        let usedResettableTool: Bool
    }

    private struct ExecutedToolOutput: Sendable, Equatable {
        let callID: String
        let toolName: String
        let output: String
    }

    private enum ValidatedFunctionCall<Context: Sendable, Output: Sendable>: Sendable {
        case tool(callID: String, name: String, arguments: String, tool: FunctionTool<Context>)
        case handoff(callID: String, name: String, arguments: String, handoff: Handoff<Context, Output>)

        var callID: String {
            switch self {
            case let .tool(callID, _, _, _), let .handoff(callID, _, _, _):
                callID
            }
        }

        var name: String {
            switch self {
            case let .tool(_, name, _, _), let .handoff(_, name, _, _):
                name
            }
        }

        var arguments: String {
            switch self {
            case let .tool(_, _, arguments, _), let .handoff(_, _, arguments, _):
                arguments
            }
        }
    }

    private func invokeFunctionCalls<Context: Sendable, Output: Sendable>(
        _ functionCalls: [FunctionCall],
        enabledTools: [FunctionTool<Context>],
        enabledHandoffs: [Handoff<Context, Output>],
        contextWrapper: RunContext<Context>,
        currentAgent: Agent<Context, Output>,
        hooks: RunHooks<Context, Output>?,
        agent: RunItemAgent,
        responseID: String?,
        newItems: inout [RunItem],
        toolInputGuardrailResults: inout [ToolInputGuardrailResult],
        toolOutputGuardrailResults: inout [ToolOutputGuardrailResult],
        trace: Trace,
        turnSpan: Span?,
        onNewItem: ((RunItem) -> Void)? = nil
    ) async throws -> FunctionCallInvocationResult<Context, Output> {
        var validatedCalls: [ValidatedFunctionCall<Context, Output>] = []
        for functionCall in functionCalls {
            guard
                let callID = nonEmpty(functionCall.callID),
                let name = nonEmpty(functionCall.name),
                let arguments = functionCall.arguments
            else {
                throw AgentError.malformedFunctionCall
            }
            if let tool = enabledTools.first(where: { $0.name == name }) {
                validatedCalls.append(.tool(callID: callID, name: name, arguments: arguments, tool: tool))
                continue
            }
            if let handoff = enabledHandoffs.first(where: { $0.toolName == name }) {
                validatedCalls.append(.handoff(callID: callID, name: name, arguments: arguments, handoff: handoff))
                continue
            }
            throw AgentError.unknownTool(name: name)
        }

        for call in validatedCalls {
            switch call {
            case .tool:
                appendRunItem(.toolCall(ToolCallItem(
                    agent: agent,
                    callID: call.callID,
                    name: call.name,
                    arguments: call.arguments,
                    responseID: responseID
                )), to: &newItems, onNewItem: onNewItem)
            case let .handoff(_, _, _, handoff):
                appendRunItem(.handoffCall(HandoffCallItem(
                    agent: agent,
                    targetAgent: RunItemAgent(name: handoff.agentName),
                    callID: call.callID,
                    name: call.name,
                    arguments: call.arguments,
                    responseID: responseID
                )), to: &newItems, onNewItem: onNewItem)
            }
        }

        var outputs: [FunctionCallOutput] = []
        var executedToolOutputs: [ExecutedToolOutput] = []
        for call in validatedCalls {
            guard case let .tool(callID, name, arguments, tool) = call else {
                continue
            }
            let toolCall = ToolCallItem(
                agent: agent,
                callID: callID,
                name: name,
                arguments: arguments,
                responseID: responseID
            )
            if let rejectedOutput = try await runToolInputGuardrails(
                tool.inputGuardrails,
                contextWrapper: contextWrapper,
                agent: agent,
                toolCall: toolCall,
                allResults: &toolInputGuardrailResults
            ) {
                outputs.append(FunctionCallOutput(callID: callID, output: rejectedOutput))
                executedToolOutputs.append(ExecutedToolOutput(
                    callID: callID,
                    toolName: name,
                    output: rejectedOutput
                ))
                appendRunItem(.toolCallOutput(ToolCallOutputItem(
                    agent: agent,
                    callID: callID,
                    output: rejectedOutput
                )), to: &newItems, onNewItem: onNewItem)
                continue
            }
            var functionSpan = await startSpan(
                trace: trace,
                parentID: turnSpan?.id,
                data: .function(FunctionSpanData(
                    name: name,
                    arguments: tracing.includeSensitiveData ? arguments : nil
                ))
            )
            let output: String
            do {
                try await callToolStartHooks(
                    hooks,
                    contextWrapper: contextWrapper,
                    agent: currentAgent,
                    tool: tool,
                    toolCall: toolCall
                )
                let rawOutput: String
                do {
                    rawOutput = try await tool.invoke(contextWrapper, arguments)
                } catch {
                    throw AgentError.toolInvocationFailed(name: name)
                }
                output = try await runToolOutputGuardrails(
                    tool.outputGuardrails,
                    contextWrapper: contextWrapper,
                    agent: agent,
                    toolCall: toolCall,
                    output: rawOutput,
                    allResults: &toolOutputGuardrailResults
                )
                try await callToolEndHooks(
                    hooks,
                    contextWrapper: contextWrapper,
                    agent: currentAgent,
                    tool: tool,
                    toolCall: toolCall,
                    output: output
                )
                functionSpan.data = .function(FunctionSpanData(
                    name: name,
                    arguments: tracing.includeSensitiveData ? arguments : nil,
                    output: tracing.includeSensitiveData ? output : nil
                ))
                functionSpan = await endSpan(functionSpan)
            } catch {
                functionSpan.error = SpanError(error)
                _ = await endSpan(functionSpan)
                throw error
            }
            outputs.append(FunctionCallOutput(callID: callID, output: output))
            executedToolOutputs.append(ExecutedToolOutput(
                callID: callID,
                toolName: name,
                output: output
            ))
            appendRunItem(.toolCallOutput(ToolCallOutputItem(
                agent: agent,
                callID: callID,
                output: output
            )), to: &newItems, onNewItem: onNewItem)
        }

        var targetAgent: Agent<Context, Output>?
        for call in validatedCalls {
            guard case let .handoff(callID, _, arguments, handoff) = call else {
                continue
            }
            guard targetAgent == nil else {
                outputs.append(FunctionCallOutput(
                    callID: callID,
                    output: "Multiple handoffs detected, ignoring this one."
                ))
                continue
            }

            var handoffSpan = await startSpan(
                trace: trace,
                parentID: turnSpan?.id,
                data: .handoff(HandoffSpanData(fromAgent: currentAgent.name))
            )
            let target: Agent<Context, Output>
            do {
                target = try await handoff.invoke(contextWrapper, arguments)
                handoffSpan.data = .handoff(HandoffSpanData(fromAgent: currentAgent.name, toAgent: target.name))
                handoffSpan = await endSpan(handoffSpan)
            } catch {
                handoffSpan.error = SpanError(error)
                _ = await endSpan(handoffSpan)
                throw error
            }
            try await callHandoffHooks(
                hooks,
                contextWrapper: contextWrapper,
                sourceAgent: currentAgent,
                targetAgent: target
            )
            let output = handoffOutput(agentName: target.name)
            outputs.append(FunctionCallOutput(callID: callID, output: output))
            appendRunItem(.handoffOutput(HandoffOutputItem(
                sourceAgent: agent,
                targetAgent: RunItemAgent(name: target.name),
                callID: callID,
                output: output
            )), to: &newItems, onNewItem: onNewItem)
            targetAgent = target
        }

        return FunctionCallInvocationResult(
            outputs: outputs,
            executedToolOutputs: executedToolOutputs,
            targetAgent: targetAgent,
            usedResettableTool: !validatedCalls.isEmpty
        )
    }

    private func runToolInputGuardrails<Context: Sendable>(
        _ guardrails: [ToolInputGuardrail<Context>],
        contextWrapper: RunContext<Context>,
        agent: RunItemAgent,
        toolCall: ToolCallItem,
        allResults: inout [ToolInputGuardrailResult]
    ) async throws -> String? {
        var priorResults: [ToolInputGuardrailResult] = []
        for guardrail in guardrails {
            let metadata = ToolGuardrailMetadata(
                kind: .input,
                name: guardrail.name,
                toolName: toolCall.name,
                callID: toolCall.callID,
                agent: agent
            )
            let output: ToolGuardrailFunctionOutput
            do {
                output = try await guardrail.execute(ToolInputGuardrailData(
                    context: contextWrapper,
                    agent: agent,
                    toolCall: toolCall
                ))
            } catch {
                throw ToolGuardrailExecutionFailed(guardrail: metadata, message: String(describing: error))
            }
            let result = ToolInputGuardrailResult(guardrail: metadata, output: output)
            allResults.append(result)
            switch output.behavior {
            case .allow:
                priorResults.append(result)
            case let .rejectContent(message):
                return message
            case .throwException:
                throw ToolInputGuardrailTripwireTriggered(result: result, priorResults: priorResults)
            }
        }
        return nil
    }

    private func runToolOutputGuardrails<Context: Sendable>(
        _ guardrails: [ToolOutputGuardrail<Context>],
        contextWrapper: RunContext<Context>,
        agent: RunItemAgent,
        toolCall: ToolCallItem,
        output: String,
        allResults: inout [ToolOutputGuardrailResult]
    ) async throws -> String {
        let currentOutput = output
        var priorResults: [ToolOutputGuardrailResult] = []
        for guardrail in guardrails {
            let metadata = ToolGuardrailMetadata(
                kind: .output,
                name: guardrail.name,
                toolName: toolCall.name,
                callID: toolCall.callID,
                agent: agent
            )
            let guardrailOutput: ToolGuardrailFunctionOutput
            do {
                guardrailOutput = try await guardrail.execute(ToolOutputGuardrailData(
                    context: contextWrapper,
                    agent: agent,
                    toolCall: toolCall,
                    output: currentOutput
                ))
            } catch {
                throw ToolGuardrailExecutionFailed(guardrail: metadata, message: String(describing: error))
            }
            let result = ToolOutputGuardrailResult(guardrail: metadata, output: guardrailOutput)
            allResults.append(result)
            switch guardrailOutput.behavior {
            case .allow:
                priorResults.append(result)
            case let .rejectContent(message):
                return message
            case .throwException:
                throw ToolOutputGuardrailTripwireTriggered(result: result, priorResults: priorResults)
            }
        }
        return currentOutput
    }

    private func callAgentStartHooks<Context: Sendable, Output: Sendable>(
        _ hooks: RunHooks<Context, Output>?,
        contextWrapper: RunContext<Context>,
        agent: Agent<Context, Output>,
        input: [ModelInputItem]
    ) async throws {
        try await hooks?.onAgentStart?(contextWrapper, agent, input)
        try await agent.hooks?.onStart?(contextWrapper, agent, input)
    }

    private func callAgentEndHooks<Context: Sendable, Output: Sendable>(
        _ hooks: RunHooks<Context, Output>?,
        contextWrapper: RunContext<Context>,
        agent: Agent<Context, Output>,
        output: Output
    ) async throws {
        try await hooks?.onAgentEnd?(contextWrapper, agent, output)
        try await agent.hooks?.onEnd?(contextWrapper, agent, output)
    }

    private func callLLMStartHooks<Context: Sendable, Output: Sendable>(
        _ hooks: RunHooks<Context, Output>?,
        contextWrapper: RunContext<Context>,
        agent: Agent<Context, Output>,
        request: ModelRequest
    ) async throws {
        try await hooks?.onLLMStart?(contextWrapper, agent, request)
        try await agent.hooks?.onLLMStart?(contextWrapper, agent, request)
    }

    private func callLLMEndHooks<Context: Sendable, Output: Sendable>(
        _ hooks: RunHooks<Context, Output>?,
        contextWrapper: RunContext<Context>,
        agent: Agent<Context, Output>,
        response: ModelResponse
    ) async throws {
        try await hooks?.onLLMEnd?(contextWrapper, agent, response)
        try await agent.hooks?.onLLMEnd?(contextWrapper, agent, response)
    }

    private func callToolStartHooks<Context: Sendable, Output: Sendable>(
        _ hooks: RunHooks<Context, Output>?,
        contextWrapper: RunContext<Context>,
        agent: Agent<Context, Output>,
        tool: FunctionTool<Context>,
        toolCall: ToolCallItem
    ) async throws {
        try await hooks?.onToolStart?(contextWrapper, agent, tool, toolCall)
        try await agent.hooks?.onToolStart?(contextWrapper, agent, tool, toolCall)
    }

    private func callToolEndHooks<Context: Sendable, Output: Sendable>(
        _ hooks: RunHooks<Context, Output>?,
        contextWrapper: RunContext<Context>,
        agent: Agent<Context, Output>,
        tool: FunctionTool<Context>,
        toolCall: ToolCallItem,
        output: String
    ) async throws {
        try await hooks?.onToolEnd?(contextWrapper, agent, tool, toolCall, output)
        try await agent.hooks?.onToolEnd?(contextWrapper, agent, tool, toolCall, output)
    }

    private func callHandoffHooks<Context: Sendable, Output: Sendable>(
        _ hooks: RunHooks<Context, Output>?,
        contextWrapper: RunContext<Context>,
        sourceAgent: Agent<Context, Output>,
        targetAgent: Agent<Context, Output>
    ) async throws {
        try await hooks?.onHandoff?(contextWrapper, sourceAgent, targetAgent)
        try await sourceAgent.hooks?.onHandoff?(contextWrapper, sourceAgent, targetAgent)
    }

    private func appendRunItem(
        _ item: RunItem,
        to newItems: inout [RunItem],
        onNewItem: ((RunItem) -> Void)?
    ) {
        newItems.append(item)
        onNewItem?(item)
    }

    private func appendHostedToolCalls(
        _ hostedToolCalls: [HostedToolCall],
        agent: RunItemAgent,
        responseID: String?,
        newItems: inout [RunItem],
        onNewItem: ((RunItem) -> Void)? = nil
    ) {
        for hostedToolCall in hostedToolCalls {
            appendRunItem(.hostedToolCall(HostedToolCallItem(
                agent: agent,
                toolCall: hostedToolCall,
                responseID: responseID
            )), to: &newItems, onNewItem: onNewItem)
        }
    }

    private func streamEventName(for item: RunItem) -> RunItemStreamEventName {
        switch item {
        case .messageOutput:
            .messageOutputCreated
        case .toolCall:
            .toolCalled
        case .toolCallOutput:
            .toolOutput
        case let .hostedToolCall(item):
            switch item.toolCall.type {
            case "mcp_approval_request":
                .mcpApprovalRequested
            case "mcp_list_tools":
                .mcpListTools
            default:
                .toolCalled
            }
        case .handoffCall:
            .handoffRequested
        case .handoffOutput:
            .handoffOccurred
        }
    }

    private func nextTurnInput(
        originalInputItems: [ModelInputItem],
        newItems: [RunItem],
        outputs: [FunctionCallOutput],
        responseID: String?
    ) -> (ModelInput, String?) {
        guard let responseID else {
            return (.items(originalInputItems + newItems.compactMap(modelInputItem)), nil)
        }
        return (.functionCallOutputs(outputs), responseID)
    }

    private func normalizedInputItems(from input: ModelInput) -> [ModelInputItem] {
        switch input {
        case let .text(text):
            [.message(role: "user", content: text)]
        case let .items(items):
            items
        case let .functionCallOutputs(outputs):
            outputs.map { .functionCallOutput(callID: $0.callID, output: $0.output) }
        }
    }

    private func guardrailInputText(from input: ModelInput) -> String {
        switch input {
        case let .text(text):
            text
        case let .items(items):
            items.compactMap { item in
                if case let .message(_, content) = item {
                    return content
                }
                if case let .contentMessage(_, content) = item {
                    return content.compactMap { part in
                        if case let .text(text) = part {
                            return text
                        }
                        return nil
                    }.joined(separator: "\n")
                }
                return nil
            }.joined(separator: "\n")
        case let .functionCallOutputs(outputs):
            outputs.map(\.output).joined(separator: "\n")
        }
    }

    private func modelInputItem(from item: RunItem) -> ModelInputItem? {
        switch item {
        case let .messageOutput(message):
            .message(role: "assistant", content: message.text)
        case let .toolCall(call):
            .functionCall(callID: call.callID, name: call.name, arguments: call.arguments)
        case let .toolCallOutput(output):
            .functionCallOutput(callID: output.callID, output: output.output)
        case .hostedToolCall:
            nil
        case let .handoffCall(call):
            .functionCall(callID: call.callID, name: call.name, arguments: call.arguments)
        case let .handoffOutput(output):
            .functionCallOutput(callID: output.callID, output: output.output)
        }
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else {
            return nil
        }
        return value
    }

    private func startTrace(name: String) async -> Trace {
        let trace = Trace(name: name)
        guard tracing.isEnabled else {
            return trace
        }
        for processor in tracing.processors {
            do {
                try await processor.onTraceStart(trace)
            } catch {}
        }
        return trace
    }

    private func endTrace(_ trace: Trace) async -> Trace {
        var endedTrace = trace
        endedTrace.endedAt = Date()
        guard tracing.isEnabled else {
            return endedTrace
        }
        for processor in tracing.processors {
            do {
                try await processor.onTraceEnd(endedTrace)
            } catch {}
        }
        return endedTrace
    }

    private func startSpan(trace: Trace, parentID: String?, data: SpanData) async -> Span {
        let span = Span(traceID: trace.id, parentID: parentID, data: data)
        guard tracing.isEnabled else {
            return span
        }
        for processor in tracing.processors {
            do {
                try await processor.onSpanStart(span)
            } catch {}
        }
        return span
    }

    private func endSpan(_ span: Span) async -> Span {
        var endedSpan = span
        endedSpan.endedAt = Date()
        guard tracing.isEnabled else {
            return endedSpan
        }
        for processor in tracing.processors {
            do {
                try await processor.onSpanEnd(endedSpan)
            } catch {}
        }
        return endedSpan
    }

    private func tracingUsage(from usage: Usage) -> Usage {
        var normalizedUsage = Usage()
        normalizedUsage.add(usage)
        return normalizedUsage
    }

    private func handoffOutput(agentName: String) -> String {
        #"{"assistant":"\#(jsonEscaped(agentName))"}"#
    }

    private func jsonEscaped(_ value: String) -> String {
        var escaped = ""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"":
                escaped += #"\""#
            case "\\":
                escaped += "\\\\"
            case "\u{08}":
                escaped += #"\b"#
            case "\u{0C}":
                escaped += #"\f"#
            case "\n":
                escaped += #"\n"#
            case "\r":
                escaped += #"\r"#
            case "\t":
                escaped += #"\t"#
            case let scalar where scalar.value < 0x20:
                escaped += String(format: "\\u%04x", scalar.value)
            default:
                escaped.unicodeScalars.append(scalar)
            }
        }
        return escaped
    }
}

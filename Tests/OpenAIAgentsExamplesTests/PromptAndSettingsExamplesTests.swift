import OpenAIAgents
import OpenAIAgentsTesting
import Testing

@Suite
struct PromptAndSettingsExamplesTests {
    @Test
    func runnerSendsPromptTemplateToTheModelRequest() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Prompt response"),
        ])
        let prompt = Prompt(
            id: "pmpt_support_answer",
            version: "3",
            variables: [
                "customer": .string("Acme"),
                "question": .inputText("How do I reset my token?"),
            ]
        )
        let agent = TextAgent<Void>(
            name: "Prompted assistant",
            prompt: prompt,
            model: model
        )

        let result = try await Runner().run(agent, input: "Help the customer.", context: ())

        let request = try #require(await model.requests.first)
        #expect(result.finalOutput == "Prompt response")
        #expect(request.prompt == prompt)
    }

    @Test
    func modelRequestCanOverridePromptSuppliedToolsDirectly() {
        let request = ModelRequest(
            prompt: Prompt(id: "pmpt_with_tools"),
            input: "Prefer local tools for this request.",
            tools: [.fileSearch(FileSearchTool(vectorStoreIDs: ["vs_local"]))],
            promptToolPolicy: .overridePromptTools
        )

        #expect(request.promptToolPolicy == .overridePromptTools)
        #expect(request.tools.count == 1)
    }

    @Test
    func runnerAcceptsMCPApprovalResponseInputItems() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Approval recorded"),
        ])
        let agent = TextAgent<Void>(name: "Approval assistant", model: model)
        let input: [ModelInputItem] = [
            .message(role: "user", content: "Approve the pending call."),
            .mcpApprovalResponse(
                approvalRequestID: "approval_123",
                approve: true,
                reason: "User confirmed."
            ),
        ]

        let result = try await Runner().run(agent, input: input, context: ())

        let request = try #require(await model.requests.first)
        #expect(result.finalOutput == "Approval recorded")
        #expect(request.input == .items(input))
    }

    @Test
    func expandedModelSettingsAreForwardedToTheModelRequest() async throws {
        let settings = ModelSettings(
            toolChoice: .hosted(.webSearch),
            truncation: .auto,
            reasoning: ModelReasoning(effort: .minimal, summary: .concise),
            verbosity: .low,
            metadata: ["example": "settings"],
            maxToolCalls: 3
        )
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Settings applied"),
        ])
        let agent = TextAgent<Void>(
            name: "Settings assistant",
            model: model,
            modelSettings: settings
        )

        let result = try await Runner().run(agent, input: "Use concise reasoning.", context: ())

        let request = try #require(await model.requests.first)
        #expect(result.finalOutput == "Settings applied")
        #expect(request.modelSettings.truncation == .auto)
        #expect(request.modelSettings.reasoning == ModelReasoning(effort: .minimal, summary: .concise))
        #expect(request.modelSettings.verbosity == .low)
        #expect(request.modelSettings.metadata == ["example": "settings"])
        #expect(request.modelSettings.maxToolCalls == 3)
        #expect(request.modelSettings.toolChoice == .hosted(.webSearch))
    }
}

import OpenAIAgents
import OpenAIAgentsTesting
import Testing

@Suite
struct HostedToolsExamplesTests {
    @Test
    func hostedToolsAgentSendsConfiguredToolsAndIncludeRequests() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "Hosted tools complete"),
        ])
        let agent = TextAgent<Void>(
            name: "Research assistant",
            model: model,
            tools: [
                .webSearch(WebSearchTool(includeSources: true)),
                .fileSearch(FileSearchTool(vectorStoreIDs: ["vs_docs"], includeSearchResults: true)),
                .codeInterpreter(CodeInterpreterTool()),
                .imageGeneration(ImageGenerationTool(model: "gpt-image-1")),
            ]
        )

        let result = try await Runner().run(agent, input: "Find, analyze, and illustrate the answer.", context: ())

        let request = try #require(await model.requests.first)
        #expect(result.finalOutput == "Hosted tools complete")
        #expect(request.tools.hostedToolKinds.contains(.webSearch))
        #expect(request.tools.hostedToolKinds.contains(.fileSearch))
        #expect(request.tools.hostedToolKinds.contains(.codeInterpreter))
        #expect(request.tools.hostedToolKinds.contains(.imageGeneration))
        #expect(request.include == [.fileSearchResults, .webSearchActionSources])
    }

    @Test
    func hostedMCPToolCanRequireApprovalWithAFilter() async throws {
        let model = FakeModel(responses: [
            ModelResponse(responseID: "resp_123", outputText: "MCP tool available"),
        ])
        let approvalPolicy = MCPRequireApproval.filter(always: ["deploy"], never: ["search"])
        let agent = TextAgent<Void>(
            name: "MCP assistant",
            model: model,
            tools: [
                .mcp(MCPTool(
                    serverLabel: "workspace",
                    endpoint: .serverURL("https://mcp.example.com"),
                    requireApproval: approvalPolicy
                )),
            ]
        )

        let result = try await Runner().run(agent, input: "Use workspace tools when helpful.", context: ())

        let request = try #require(await model.requests.first)
        let mcpTool = try #require(request.tools.firstMCPTool)
        #expect(result.finalOutput == "MCP tool available")
        #expect(mcpTool.serverLabel == "workspace")
        #expect(mcpTool.requireApproval == approvalPolicy)
    }
}

private enum HostedToolKind: Equatable {
    case webSearch
    case fileSearch
    case codeInterpreter
    case imageGeneration
}

private extension Array where Element == ModelTool {
    var hostedToolKinds: [HostedToolKind] {
        compactMap { tool in
            switch tool {
            case .webSearch:
                .webSearch
            case .fileSearch:
                .fileSearch
            case .codeInterpreter:
                .codeInterpreter
            case .imageGeneration:
                .imageGeneration
            case .function, .mcp:
                nil
            }
        }
    }

    var firstMCPTool: MCPTool? {
        for tool in self {
            if case let .mcp(mcpTool) = tool {
                return mcpTool
            }
        }
        return nil
    }
}

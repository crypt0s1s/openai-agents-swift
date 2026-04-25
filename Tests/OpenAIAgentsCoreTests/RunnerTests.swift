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
        #expect(result.finalOutput == "Hello there")
        #expect(result.rawResponses == [ModelResponse(responseID: "resp_123", outputText: "Hello there")])
        #expect(result.lastResponseID == "resp_123")
        #expect(result.lastAgent.name == "test")
        let requests = await model.requests
        #expect(requests == [
            ModelRequest(systemInstructions: "Be brief.", input: "Hello", previousResponseID: nil),
        ])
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
}

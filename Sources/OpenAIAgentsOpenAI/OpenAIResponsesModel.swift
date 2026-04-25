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
        let response = try await client.responses.create(OpenAIResponseCreateRequest(
            model: model,
            input: openAIInput(from: request.input),
            instructions: request.systemInstructions,
            previousResponseID: request.previousResponseID,
            tools: request.tools.map(openAITool),
            text: openAITextConfig(from: request.outputFormat)
        ))

        return ModelResponse(
            responseID: response.id,
            outputText: response.outputText,
            functionCalls: functionCalls(from: response)
        )
    }

    private func openAIInput(from input: ModelInput) -> OpenAIResponseInput {
        switch input {
        case let .text(text):
            .text(text)
        case let .functionCallOutputs(outputs):
            .items(outputs.map { output in
                .functionCallOutput(OpenAIResponseFunctionCallOutputInputItem(
                    callID: output.callID,
                    output: output.output
                ))
            })
        }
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
        }
    }

    private func openAITextConfig(from outputFormat: ModelOutputFormat?) -> OpenAIResponseTextConfig? {
        guard let outputFormat else {
            return nil
        }

        return OpenAIResponseTextConfig(format: .jsonSchema(
            name: outputFormat.name,
            schema: openAIJSONSchema(from: outputFormat.schema),
            description: outputFormat.description,
            strict: outputFormat.strict
        ))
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
}

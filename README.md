# OpenAI Agents Swift

A Swift-native Agents SDK built on top of `openai-swift`.

This package ports the core OpenAI Agents SDK concepts to Swift using
`async/await`, `AsyncSequence`, `Sendable`, and strongly typed public APIs where
practical. It is experimental and not an official OpenAI SDK.

## Status and Disclaimer

This package was built quickly to explore a Swift-native implementation that
matches OpenAI Agents SDK functionality closely enough for experimentation. It
has not been hardened for production use, and no functionality, compatibility,
or API stability is guaranteed. Use it at your own risk.

## Features

- Agents with instructions, tools, handoffs, guardrails, sessions, and lifecycle hooks
- Non-streaming and streaming runner APIs
- Function tools with Codable input decoding and JSON-compatible output
- Hosted OpenAI tools including web search, file search, code interpreter, image generation, and hosted MCP request shapes
- Prompt configuration and prompt tool ownership policy
- Responses model settings including reasoning, verbosity, truncation, metadata, and max tool calls
- Tracing primitives and in-memory trace processor for tests
- Testing helpers, including a deterministic fake model
- Swift Testing based test suite and compile-checked API examples

## Installation

Add the package to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/crypt0s1s/openai-agents-swift.git", branch: "main"),
]
```

Then add the aggregate `OpenAIAgents` product to your target:

```swift
.target(
    name: "App",
    dependencies: [
        .product(name: "OpenAIAgents", package: "openai-agents-swift"),
    ]
)
```

You can also depend on lower-level products directly:

- `OpenAIAgentsCore`
- `OpenAIAgentsOpenAI`
- `OpenAIAgentsTesting`

## Basic Usage

```swift
import OpenAIAgents

let client = OpenAIClient(apiKey: ProcessInfo.processInfo.environment["OPENAI_API_KEY"] ?? "")
let model = OpenAIResponsesModel(client: client, model: "gpt-4.1-mini")

let agent = TextAgent<Void>(
    name: "Assistant",
    instructions: "You are a concise assistant.",
    model: model
)

let result = try await Runner().run(
    agent,
    input: "Write one sentence about Swift concurrency.",
    context: ()
)

print(result.finalOutput)
```

## Function Tools

```swift
struct WeatherInput: Codable, Sendable {
    let city: String
}

let weatherParameters: JSONSchema = [
    "type": .string("object"),
    "properties": .object([
        "city": .object(["type": .string("string")]),
    ]),
    "required": .array([.string("city")]),
    "additionalProperties": .bool(false),
]

let weatherTool = FunctionTool<Void>(
    name: "get_weather",
    description: "Get the current weather for a city.",
    parameters: weatherParameters
) { _, arguments in
    let input = try JSONDecoder().decode(WeatherInput.self, from: Data(arguments.utf8))
    return "It is sunny in \(input.city)."
}

let agent = TextAgent<Void>(
    name: "Weather",
    instructions: "Use tools when useful.",
    model: model,
    functionTools: [weatherTool]
)
```

## Streaming

```swift
let stream = await Runner().runStreamed(
    agent,
    input: "Answer and use tools if needed.",
    context: ()
)

for try await event in stream {
    print(event)
}
```

## Testing

The `OpenAIAgentsTesting` product includes `FakeModel` and trace helpers for
deterministic tests without network access.

Run the test suite with:

```bash
swift test
```

## Status

The package targets core text-agent use cases first. Some broader parity areas
remain intentionally deferred, including local MCP transports, Chat Completions
model support for Agents, realtime agents, voice, and full tracing exporter
parity.

## License

MIT. See [LICENSE](LICENSE).

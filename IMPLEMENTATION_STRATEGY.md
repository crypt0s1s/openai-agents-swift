# OpenAI Agents SDK Swift Implementation Strategy

## Feasibility

Rewriting the OpenAI Agents SDK in Swift is feasible, but a full feature-equivalent port is a medium-to-large SDK project rather than a mechanical translation.

The cloned Python implementation is broad:

- 277 Python source files under `src/agents`
- 88,776 source lines
- 260 Python test files
- 131,419 test lines
- 210 example files
- Major subsystems: agents, run loop, tools, handoffs, guardrails, sessions, tracing, OpenAI model providers, Chat Completions conversion, Responses conversion, realtime, voice, MCP, sandbox agents, shell/apply-patch tools, memory backends, and extensions

The project is feasible if the Swift version is staged around a stable core:

1. Core text agent runner on the Responses API
2. Function tools and structured outputs
3. Handoffs and guardrails
4. Streaming
5. Sessions and tracing
6. Optional advanced packages for MCP, realtime, voice, sandbox, and storage integrations

It is not realistic to start with a complete 1:1 rewrite of every Python feature. The Python SDK leans heavily on dynamic Python facilities such as runtime type introspection, decorators, Pydantic model generation, docstring parsing, and dynamic OpenAI SDK response types. Swift can support the same concepts, but the public API needs to be Swift-native rather than a literal translation.

## Current External Constraints

OpenAI's documented official SDK list currently covers JavaScript/TypeScript, Python, .NET, Java, and Go. Swift appears under community libraries, not official SDKs. For this project, keep OpenAI API support in a separate local `openai-swift` package rather than burying a one-off HTTP client inside the Agents SDK.

The Responses API should be the primary backend for v1. OpenAI docs describe Responses as the recommended API for new projects and the future-facing agentic primitive, while Chat Completions remains supported. The Python SDK still supports both Responses and Chat Completions, but a new Swift port should avoid doubling the provider surface before the runner is stable.

Realtime agents should be treated as a separate milestone. The Python realtime layer is beta and has a different lifecycle from text runs: it manages a long-lived session, audio/text events, tool execution, interruptions, and transport state. Swift can implement this well, especially for Apple platforms, but it should not block the first text-agent SDK.

## OpenAI Swift Dependency Strategy

Use `openai-swift` as a sibling Swift package that starts as a partial OpenAI API SDK and can grow into a fuller SDK over time.

For Agents v1, `openai-swift` should expose only the endpoint surface needed by `OpenAIAgentsOpenAI`:

- Responses create
- Responses streaming
- Responses request/response/event wire models
- structured output request models
- function and hosted tool request models
- usage and request-id extraction
- auth, base URL, headers, and user-agent configuration
- retry/error normalization hooks
- Conversations APIs if OpenAI-managed sessions are included in v1

Do not make the Agents package own these wire models directly. `OpenAIAgentsOpenAI` should depend on `openai-swift` and translate from Agents core types into `openai-swift` request types. This keeps the OpenAI API surface reusable and avoids trapping future SDK growth inside the Agents provider package.

Keep `openai-swift` partial but intentionally extensible:

- Public package name: `OpenAI`
- Initial targets: `OpenAI`, `OpenAITesting`
- Internal transport protocol for HTTP and streaming
- Endpoint namespaces that can expand later, such as `client.responses.create(...)`
- Strict `Codable` models for request and response payloads
- Fixture-based wire tests copied from or compared against `openai-go`, JS, and Python payloads

The dependency direction should be:

```text
OpenAIAgentsCore
  no OpenAI dependency

openai-swift / OpenAI
  low-level OpenAI API client and wire models

OpenAIAgentsOpenAI
  depends on OpenAIAgentsCore and OpenAI
  adapts Agents model requests to OpenAI Responses requests

OpenAIAgents
  aggregate package that wires the default OpenAI provider
```

## Source Implementation Strategy

Now that `openai-agents-js` is available locally, use it as the main structural reference for the Swift package. The JS/TS SDK is more useful than a Go API-client implementation because it is an actual Agents SDK and already solves many of the same "dynamic Python to static-ish language" translation problems.

Recommended source-of-truth split:

- Python SDK: behavioral authority for edge cases and mature feature parity.
- JS/TS SDK: primary structural and public API reference for a non-Python Agents SDK.
- Official Go SDK: primary low-level reference for `openai-swift` API client shape, request options, wire models, streaming, and endpoint organization.
- Swift SDK: final API should still be Swift-native, using `Codable`, `Sendable`, `AsyncSequence`, actors, and explicit schemas or macros.

The JS clone has a package split that closely matches the proposed Swift target split:

- `packages/agents-core`: agents, runner, tools, handoffs, guardrails, sessions, tracing, MCP, shell/apply-patch primitives
- `packages/agents-openai`: OpenAI provider, Responses model, Chat Completions model, hosted tools, OpenAI sessions, tracing exporter
- `packages/agents-realtime`: realtime voice agents and transport shims
- `packages/agents-extensions`: optional integrations
- `packages/agents`: aggregate package that wires the default OpenAI provider

This should change the Swift planning posture: do not design module boundaries from scratch. Start by mirroring the JS package seams, then adapt naming and concurrency semantics to Swift.

## Target Shape

Use Swift Package Manager with multiple library targets:

- `OpenAIAgents`: public user-facing SDK
- `OpenAIAgentsCore`: run loop, agent model, tools, handoffs, guardrails, sessions
- `OpenAIAgentsOpenAI`: OpenAI-specific model provider that depends on the sibling `OpenAI` package
- `OpenAIAgentsTracing`: trace/span model and exporters
- `OpenAIAgentsRealtime`: optional realtime WebSocket and audio session layer
- `OpenAIAgentsMCP`: optional MCP client integration
- `OpenAIAgentsSandbox`: optional sandbox/shell/apply-patch tooling
- `OpenAIAgentsTesting`: fake model, fake tool, and deterministic runner helpers

Keep the first package server-capable on macOS and Linux. Apple-platform conveniences can live behind conditional targets later.

This target shape intentionally mirrors the JS package layout, with the main difference that Swift should split test helpers into an explicit `OpenAIAgentsTesting` target and keep sandbox as an optional later package rather than pulling it into core immediately.

## Swift API Principles

The Swift SDK should preserve the conceptual model, not the Python syntax.

Use `struct` and `actor` boundaries deliberately:

- `Agent<Context, Output>` as the main configuration type
- `Runner` or `AgentRunner` as an `actor` or concurrency-safe service
- `Model` and `ModelProvider` protocols matching the Python abstraction
- `Tool<Context>` protocol for type-erased tools
- `FunctionTool<Context, Input, Output>` for strongly typed Swift tools
- `RunContext<Context>` as a mutable context wrapper with usage and run metadata
- `RunResult<Output>` and `RunResultStream<Output>` for non-streaming and streaming results
- `Session` protocol for conversation persistence
- `TraceProcessor` protocol for observability integrations

Avoid Python-style global mutable defaults where possible. Where compatibility requires defaults, isolate them in a concurrency-safe `SDKConfiguration` actor or value.

## Core Architecture

### 1. Model Boundary

Start with one normalized model protocol:

```swift
public protocol Model: Sendable {
    func getResponse(_ request: ModelRequest) async throws -> ModelResponse
    func streamResponse(_ request: ModelRequest) -> AsyncThrowingStream<ResponseStreamEvent, Error>
}
```

`ModelRequest` should contain:

- system instructions
- input items
- model settings
- tool definitions
- handoff tool definitions
- output schema
- tracing mode
- previous response id
- conversation id
- prompt configuration

This mirrors the Python `Model.get_response` and `stream_response` contracts while allowing Swift-native request types.

### 2. Responses-First OpenAI Provider

Implement `OpenAIResponsesModel` first:

- `POST /v1/responses`
- streaming via server-sent events or streamed HTTP response
- built-in hosted tools: web search, file search, computer use, code interpreter, image generation, hosted MCP where the API supports them
- function tools with strict JSON schema
- structured outputs via `text.format`
- previous response id and conversation id
- usage extraction
- provider retry advice

Defer Chat Completions until the core runner has parity tests. If added, keep conversion isolated in an `OpenAIChatCompletionsModel` module, as Python does.

### 3. Run Loop

Port the run-loop behavior before porting optional integrations.

The minimum v1 loop:

1. Normalize caller input into model input items.
2. Resolve current agent instructions, model, tools, handoffs, and output schema.
3. Run input guardrails for the starting agent.
4. Call the model.
5. Convert model output into run items.
6. If final output is present, validate and run output guardrails.
7. If a handoff is present, switch current agent and continue.
8. If tool calls are present, execute tools, append tool outputs, and continue.
9. Stop at `maxTurns` with a typed error.

The Python implementation has substantially more behavior around approvals, resumable interrupted runs, server conversation tracking, prompt cache keys, sandbox runtime, tracing spans, and streaming persistence. Keep those as explicit second-pass features after the basic turn loop is deterministic.

### 4. Tools

Do not try to reproduce Python decorators directly.

Provide two routes:

- Explicit tool construction:

```swift
let weather = FunctionTool(
    name: "get_weather",
    description: "Get current weather for a city.",
    inputSchema: WeatherInput.schema
) { context, input in
    WeatherOutput(summary: "Sunny")
}
```

- Optional Swift macro later:

```swift
@AgentTool("Get current weather for a city.")
func getWeather(city: String) async throws -> String
```

The explicit route should ship first. Macros are useful but should not be required for the core SDK.

Tool schema generation should be handled by a small JSON Schema layer for `Codable` types. If Swift reflection is insufficient, require schemas explicitly and add macro-generated schemas later.

### 5. Structured Output

Use generic output types:

```swift
let agent = Agent<MyContext, SupportDecision>(
    name: "Support triage",
    instructions: "...",
    outputType: SupportDecision.self
)
```

Require either:

- `Output: Codable & JSONSchemaRepresentable`
- or an explicit `OutputSchema`

Runtime should validate model output before exposing `finalOutput`.

### 6. Handoffs

Represent handoffs as tools internally, same conceptual design as Python:

- handoff name and description
- target agent
- optional input schema
- optional input filter/history mapper
- hooks before/after handoff

For v1, support same-context handoffs first. Cross-context handoffs can follow after the type-erasure design is stable.

### 7. Guardrails

Support input and output guardrails as async closures:

```swift
public struct InputGuardrail<Context>: Sendable {
    public let run: @Sendable (RunContext<Context>, AgentBox, [InputItem]) async throws -> GuardrailResult
}
```

Match Python behavior:

- input guardrails run only for the first agent
- output guardrails run before final result completion
- tripwires produce typed errors

Tool guardrails can be a later v1.x feature.

### 8. Streaming

Expose streaming as `AsyncThrowingStream<RunStreamEvent, Error>`.

Core stream event groups:

- raw model events
- run item produced
- agent updated
- final output available
- tool started/completed
- error

Keep the event model close to Python's `RawResponsesStreamEvent`, `RunItemStreamEvent`, and `AgentUpdatedStreamEvent`, but use Swift enums with associated values.

### 9. Sessions

Start with protocol plus memory implementation:

- `Session`
- `MemorySession`
- `SQLiteSession` if SQLite dependency is acceptable

Defer Redis, MongoDB, Dapr, SQLAlchemy equivalents, encryption wrappers, and OpenAI compaction sessions.

### 10. Tracing

Build tracing early enough that the run loop does not need to be rewritten later:

- `Trace`
- `Span`
- `SpanData`
- `TraceProcessor`
- `ConsoleTraceProcessor`
- no-op processor

Defer backend export until the request shape and auth behavior are verified.

## Phased Delivery Plan

### Phase 0: Product Boundary

Output:

- Public compatibility matrix
- Non-goals for v1
- Swift package scaffold
- Basic CI for macOS and Linux

Decisions:

- Minimum Swift version
- Minimum platforms
- Whether to use FoundationNetworking only or an HTTP abstraction
- Whether to depend on a JSON Schema package or implement a small local one

### Phase 1: Core Types and Fake Runner

Output:

- `Agent`
- `Runner`
- `RunConfig`
- `ModelSettings`
- `Model`, `ModelProvider`
- `RunResult`
- `RunItem`
- fake model and tests

Acceptance:

- agent with fake model returns final text
- max-turns behavior is tested
- handoff-free tool-free run loop is deterministic

### Phase 2: Function Tools

Output:

- `FunctionTool`
- tool schema model
- JSON argument parsing and validation
- tool output conversion
- tool errors and configurable error formatting

Acceptance:

- model emits function call
- SDK invokes Swift tool
- tool output is appended and model is called again
- tool failures can be returned as model-visible output or thrown

### Phase 3: Responses API Provider

Output:

- `openai-swift` dependency with the required Responses surface
- Responses create request/response models
- non-streaming Responses model
- environment/default API key configuration
- request id and usage handling

Acceptance:

- live smoke test can run with `OPENAI_API_KEY`
- fake HTTP tests cover request conversion
- function tool and structured output payloads match Responses API shape

### Phase 4: Structured Outputs and Guardrails

Output:

- output schema abstraction
- `Codable` decoding path
- input/output guardrails
- typed tripwire errors

Acceptance:

- typed final output is decoded and validated
- invalid model output produces a typed SDK error
- input and output guardrail trips are tested

### Phase 5: Handoffs

Output:

- handoff type
- handoff-as-tool conversion
- current-agent switching
- handoff run items

Acceptance:

- model can transfer from one agent to another
- handoff history and output item conversion are covered by tests

### Phase 6: Streaming

Output:

- Responses streaming transport
- `AsyncThrowingStream<RunStreamEvent, Error>`
- streaming tool-call argument accumulation
- final result streaming wrapper

Acceptance:

- streamed text events surface incrementally
- streamed tool calls execute correctly
- stream completion and cancellation release resources

### Phase 7: Sessions and Tracing

Output:

- memory session
- optional SQLite session
- trace/span types
- trace processors
- run-loop trace integration

Acceptance:

- session history is included across runs
- generated items persist after successful runs
- spans are created for agent, model, tool, handoff, and guardrail activity

### Phase 8: Optional Integrations

Implement these as separate packages after the core SDK is stable:

- MCP client support
- realtime agents
- voice helpers
- sandbox agents
- local shell and apply-patch tools
- code interpreter and hosted tool wrappers beyond the basic Responses payloads
- storage integrations
- tracing backend export
- Swift macro package for function tools and JSON schemas

## Test Strategy

Use the Python tests as behavior references, not files to translate line-by-line.

Recommended test layers:

- pure unit tests for run-loop state transitions
- fake model tests for tools, handoffs, guardrails, and max turns
- request conversion tests using encoded JSON snapshots
- fake HTTP transport tests for OpenAI Responses
- live tests behind `OPENAI_API_KEY` and an explicit test flag
- concurrency tests for stream cancellation and tool execution

Create a test parity map:

- Python test name
- Swift test target
- status: not applicable, planned, covered, intentionally deferred
- notes

## Main Risks

1. Dynamic function schema generation
   - Python uses runtime inspection, Pydantic, and docstring parsing.
   - Swift should start with explicit schemas, then add macros.

2. OpenAI API type drift
   - Python imports generated OpenAI SDK types.
   - Swift should isolate wire types in `OpenAIAgentsOpenAI` and make conversion tests strict.

3. Streaming complexity
   - Tool arguments, partial events, cancellation, and final result assembly are easy to get wrong.
   - Start with non-streaming and fake streaming tests before live streaming.

4. Realtime scope
   - Realtime is a different product shape and currently beta in the Python docs.
   - Keep it out of the initial core package.

5. Sandbox scope
   - Sandbox agents include filesystem, shell, mounts, capabilities, memory, and third-party providers.
   - Treat this as its own product track.

6. Cross-platform Swift networking
   - Foundation behavior differs between Darwin and Linux.
   - Keep networking behind a small transport protocol from the start.

7. Concurrency correctness
   - Tool execution, stream cancellation, trace processing, and sessions all need `Sendable` discipline.
   - Prefer actors for mutable shared SDK state.

## Recommended V1 Scope

V1 should include:

- sibling `openai-swift` package with partial Responses support
- Swift Package Manager package
- core `Agent`
- core `Runner`
- non-streaming Responses API model
- fake model test support
- function tools with explicit schemas
- typed structured outputs
- handoffs
- input/output guardrails
- memory session
- basic tracing
- examples for hello world, function tool, structured output, handoff, session

V1 should defer:

- Chat Completions compatibility
- realtime and voice
- MCP
- sandbox agents
- local shell/apply-patch tools
- storage backends beyond memory and maybe SQLite
- Swift macros
- backend trace export
- exact public API parity with Python

## Initial Repository Tasks

1. Build an `openai-go` to `openai-swift` API map for Responses, Conversations, request options, streaming, and shared error handling.
2. Scaffold `openai-swift` with `OpenAI` and `OpenAITesting` targets.
3. Implement the partial `openai-swift` Responses client against fake HTTP/streaming transport.
4. Build a JS-to-Swift Agents API map from `openai-agents-js/packages/agents-core/src/index.ts`, `packages/agents-openai/src/index.ts`, and `packages/agents/src/index.ts`.
5. Create `openai-agents-swift/Package.swift` with core, provider, tracing, and testing targets.
6. Add `Sources/OpenAIAgentsCore` with protocol and value types only.
7. Add a fake model and first runner tests.
8. Port the minimal run loop against fake model behavior, using JS `Runner` and Python `Runner` as behavior references.
9. Add function tool execution, using JS `tool()` shape as the closest API reference and Python tests for edge behavior.
10. Add `OpenAIAgentsOpenAI` provider code that adapts Agents model requests to `openai-swift` Responses requests.
11. Add live smoke example gated by environment.
12. Build the parity map across Python, JS, and Go/OpenAI wire tests.

## Project Verdict

Feasible, provided the project is framed as a Swift-native Agents SDK that reaches conceptual parity in phases. A direct complete rewrite of the entire Python SDK, including realtime, voice, MCP, sandbox, memory extensions, and tracing export, should be treated as a multi-release effort.

The right first milestone is not "port every file." It is "ship a small Swift SDK that can run a real Responses-backed agent with Swift tools, structured output, handoffs, guardrails, sessions, and streaming-safe architecture."

## References

- Local source: `openai-agents-python/src/agents`
- Local tests: `openai-agents-python/tests`
- Local JS source: `openai-agents-js/packages`
- Local Go source: `openai-go`
- OpenAI Agents SDK docs: https://developers.openai.com/api/docs/guides/agents
- Responses API migration guide: https://developers.openai.com/api/docs/guides/migrate-to-responses
- Python realtime agents guide: https://openai.github.io/openai-agents-python/realtime/guide/
- OpenAI API libraries page: https://platform.openai.com/docs/libraries/javascript

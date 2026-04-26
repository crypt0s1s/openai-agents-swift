import OpenAIAgentsCore
import Testing

@Suite
struct ModelSettingsTests {
    @Test
    func resolvedOverrideUpdatesNewFieldsAndNilPreservesBaseValues() {
        let base = ModelSettings(
            truncation: .disabled,
            reasoning: ModelReasoning(effort: .low, summary: .auto),
            verbosity: .medium,
            metadata: ["base": "true"],
            maxToolCalls: 2
        )
        let override = ModelSettings(
            truncation: .auto,
            reasoning: ModelReasoning(effort: .high, summary: .detailed),
            verbosity: .high,
            metadata: ["override": "true"],
            maxToolCalls: 5
        )

        #expect(base.resolved(overriding: override) == ModelSettings(
            truncation: .auto,
            reasoning: ModelReasoning(effort: .high, summary: .detailed),
            verbosity: .high,
            metadata: ["override": "true"],
            maxToolCalls: 5
        ))
        #expect(base.resolved(overriding: ModelSettings()) == base)
    }
}

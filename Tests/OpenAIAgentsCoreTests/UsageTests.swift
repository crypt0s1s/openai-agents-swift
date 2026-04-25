import OpenAIAgentsCore
import Testing

@Suite
struct UsageTests {
    @Test
    func usageDefaultsToZero() {
        #expect(Usage() == Usage(
            requests: 0,
            inputTokens: 0,
            outputTokens: 0,
            totalTokens: 0,
            inputTokensDetails: [],
            outputTokensDetails: [],
            requestUsageEntries: []
        ))
    }

    @Test
    func addSumsCountersAppendsDetailsAndSynthesizesSingleRequestEntry() {
        var usage = Usage(
            requests: 1,
            inputTokens: 3,
            outputTokens: 4,
            totalTokens: 7,
            inputTokensDetails: [["cached_tokens": 1]],
            outputTokensDetails: [["reasoning_tokens": 2]]
        )

        usage.add(Usage(
            requests: 1,
            inputTokens: 5,
            outputTokens: 6,
            totalTokens: 11,
            inputTokensDetails: [["cached_tokens": 3]],
            outputTokensDetails: [["reasoning_tokens": 4]]
        ))

        #expect(usage.requests == 2)
        #expect(usage.inputTokens == 8)
        #expect(usage.outputTokens == 10)
        #expect(usage.totalTokens == 18)
        #expect(usage.inputTokensDetails == [["cached_tokens": 1], ["cached_tokens": 3]])
        #expect(usage.outputTokensDetails == [["reasoning_tokens": 2], ["reasoning_tokens": 4]])
        #expect(usage.requestUsageEntries == [
            RequestUsage(
                inputTokens: 5,
                outputTokens: 6,
                totalTokens: 11,
                inputTokensDetails: ["cached_tokens": 3],
                outputTokensDetails: ["reasoning_tokens": 4]
            ),
        ])
    }

    @Test
    func addDoesNotSynthesizeRequestEntryForZeroTokenUsage() {
        var usage = Usage()

        usage.add(Usage(requests: 1))

        #expect(usage.requests == 1)
        #expect(usage.requestUsageEntries.isEmpty)
    }

    @Test
    func addPreservesExistingRequestEntriesIncludingEndpoint() {
        var usage = Usage()
        let requestUsage = RequestUsage(
            inputTokens: 1,
            outputTokens: 2,
            totalTokens: 3,
            endpoint: "/v1/responses"
        )

        usage.add(Usage(
            requests: 1,
            inputTokens: 1,
            outputTokens: 2,
            totalTokens: 3,
            requestUsageEntries: [requestUsage]
        ))

        #expect(usage.requestUsageEntries == [requestUsage])
    }
}

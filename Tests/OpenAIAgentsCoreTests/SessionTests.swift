import OpenAIAgentsCore
import Testing

@Suite
struct SessionTests {
    @Test
    func memorySessionInitializesWithIDAndItems() async throws {
        let items: [ModelInputItem] = [.message(role: "user", content: "Hello")]
        let session = MemorySession(sessionID: "session_1", initialItems: items)

        #expect(await session.sessionID == "session_1")
        #expect(try await session.getItems(limit: nil) == items)
    }

    @Test
    func getItemsNilReturnsAllItems() async throws {
        let session = MemorySession(initialItems: [
            .message(role: "user", content: "One"),
            .message(role: "assistant", content: "Two"),
        ])

        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "One"),
            .message(role: "assistant", content: "Two"),
        ])
    }

    @Test
    func getItemsLimitReturnsLatestItemsInChronologicalOrder() async throws {
        let session = MemorySession(initialItems: [
            .message(role: "user", content: "One"),
            .message(role: "assistant", content: "Two"),
            .message(role: "user", content: "Three"),
        ])

        #expect(try await session.getItems(limit: 2) == [
            .message(role: "assistant", content: "Two"),
            .message(role: "user", content: "Three"),
        ])
    }

    @Test(arguments: [0, -1])
    func getItemsNonPositiveLimitReturnsEmpty(limit: Int) async throws {
        let session = MemorySession(initialItems: [
            .message(role: "user", content: "One"),
        ])

        #expect(try await session.getItems(limit: limit).isEmpty)
    }

    @Test
    func addPopAndClearItems() async throws {
        let session = MemorySession(initialItems: [
            .message(role: "user", content: "One"),
        ])

        try await session.addItems([
            .message(role: "assistant", content: "Two"),
            .message(role: "user", content: "Three"),
        ])
        #expect(try await session.popItem() == .message(role: "user", content: "Three"))
        #expect(try await session.getItems(limit: nil) == [
            .message(role: "user", content: "One"),
            .message(role: "assistant", content: "Two"),
        ])

        try await session.clearSession()
        #expect(try await session.getItems(limit: nil).isEmpty)
        #expect(try await session.popItem() == nil)
    }
}

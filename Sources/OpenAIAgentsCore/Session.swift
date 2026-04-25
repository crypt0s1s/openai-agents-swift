import Foundation

public protocol Session: Sendable {
    var sessionID: String { get async }
    func getItems(limit: Int?) async throws -> [ModelInputItem]
    func addItems(_ items: [ModelInputItem]) async throws
    func popItem() async throws -> ModelInputItem?
    func clearSession() async throws
}

public struct SessionSettings: Sendable, Equatable {
    public let limit: Int?

    public init(limit: Int? = nil) {
        self.limit = limit
    }
}

public actor MemorySession: Session {
    public let sessionID: String
    private var items: [ModelInputItem]

    public init(sessionID: String = UUID().uuidString, initialItems: [ModelInputItem] = []) {
        self.sessionID = sessionID
        self.items = initialItems
    }

    public func getItems(limit: Int?) async throws -> [ModelInputItem] {
        guard let limit else {
            return items
        }
        guard limit > 0 else {
            return []
        }
        return Array(items.suffix(limit))
    }

    public func addItems(_ items: [ModelInputItem]) async throws {
        self.items.append(contentsOf: items)
    }

    public func popItem() async throws -> ModelInputItem? {
        items.popLast()
    }

    public func clearSession() async throws {
        items.removeAll()
    }
}

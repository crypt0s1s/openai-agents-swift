public struct Agent<Context: Sendable, Output: Sendable>: Sendable {
    public let name: String
    public let instructions: String?
    public let model: any Model
}

public typealias TextAgent<Context: Sendable> = Agent<Context, String>

public extension Agent where Output == String {
    init(
        name: String,
        instructions: String? = nil,
        model: any Model
    ) {
        self.name = name
        self.instructions = instructions
        self.model = model
    }
}

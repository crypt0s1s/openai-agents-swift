public struct RunContext<Context: Sendable>: Sendable {
    public let context: Context
    public var usage: Usage

    public init(_ context: Context, usage: Usage = Usage()) {
        self.context = context
        self.usage = usage
    }
}

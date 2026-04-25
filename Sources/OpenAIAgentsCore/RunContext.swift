public struct RunContext<Context: Sendable>: Sendable {
    public let context: Context

    public init(_ context: Context) {
        self.context = context
    }
}

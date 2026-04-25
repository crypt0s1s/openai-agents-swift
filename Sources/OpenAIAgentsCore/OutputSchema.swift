import Foundation

public struct OutputSchema<Output: Sendable>: Sendable {
    public let name: String
    public let description: String?
    public let schema: JSONSchema
    public let strict: Bool
    public let parse: @Sendable (String) throws -> Output

    public init(
        name: String,
        description: String? = nil,
        schema: JSONSchema,
        strict: Bool = true,
        parse: @escaping @Sendable (String) throws -> Output
    ) {
        self.name = name
        self.description = description
        self.schema = schema
        self.strict = strict
        self.parse = parse
    }

    var modelOutputFormat: ModelOutputFormat {
        ModelOutputFormat(
            name: name,
            description: description,
            schema: schema,
            strict: strict
        )
    }
}

public extension OutputSchema where Output: Decodable {
    init(
        name: String,
        description: String? = nil,
        schema: JSONSchema,
        strict: Bool = true
    ) {
        self.init(
            name: name,
            description: description,
            schema: schema,
            strict: strict
        ) { text in
            try JSONDecoder().decode(Output.self, from: Data(text.utf8))
        }
    }
}

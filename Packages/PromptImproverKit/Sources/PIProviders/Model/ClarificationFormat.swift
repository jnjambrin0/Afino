/// The same JSON shape on both APIs. The optional draft envelope is never
/// streamed to the display or persisted in history.
struct ClarificationFormat: Encodable, Equatable {
    struct Schema: Encodable, Equatable {
        struct Item: Encodable, Equatable { var type = "string" }
        struct List: Encodable, Equatable {
            var type = "array"
            var items = Item()
        }
        struct Properties: Encodable, Equatable {
            var prompt = Item()
            var questions = List()
        }
        enum CodingKeys: String, CodingKey { case type, properties, required, additionalProperties }
        var type = "object"
        var properties = Properties()
        var required = ["prompt", "questions"]
        var additionalProperties = false
    }
    var type = "json_schema"
    var schema = Schema()
    var name: String?
    var strict: Bool?
}

struct WireKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ name: String) { stringValue = name }
    init?(intValue: Int) { return nil }
    init?(stringValue: String) { self.init(stringValue) }
}

extension EngineRequest {
    /// Used by the app and the metered end-to-end evaluation.
    public mutating func enableClarifications() {
        requestClarifications = true
        serverSideFallback = false
        systemBlocks.append("""
            For this call only, put the entire ready-to-copy rewrite in the prompt field.
            In questions, return an empty array unless the user alone can supply an essential
            missing fact. Ask at most three short, distinct questions together in the draft's
            language. Never ask for secrets or preferences that are merely nice to have.
            The base prompt must stand on its own with placeholders if needed.
            """)
    }
}

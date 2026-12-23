import IDDText

/// A value of JSON as Python's `json` reads and writes it.
public indirect enum JSONValue: Sendable {
    case null
    case bool(Bool)
    /// The digits as `str(int(…))` writes them: an integer of Python has no largest value.
    case integer(Str)
    case number(Double)
    case string(Str)
    case array([JSONValue])
    case object(JSONObject)

    public var string: Str? { if case .string(let text) = self { text } else { nil } }
    public var array: [JSONValue]? { if case .array(let items) = self { items } else { nil } }
    public var object: JSONObject? { if case .object(let object) = self { object } else { nil } }
    public var isNull: Bool { if case .null = self { true } else { false } }
}

extension JSONValue: ExpressibleByStringInterpolation, ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral {
    public init(stringLiteral value: String) { self = .string(Str(value)) }
    public init(stringInterpolation: Str.StringInterpolation) { self = .string(Str(stringInterpolation: stringInterpolation)) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }

    public static func strings(_ texts: some Sequence<Str>) -> JSONValue { .array(texts.map { .string($0) }) }
}

/// An object of JSON. As in a dictionary of Python the keys keep the order in which they came first, and a key that is
/// written twice has its last value.
public struct JSONObject: Sendable, ExpressibleByDictionaryLiteral {
    public private(set) var keys: [Str] = []
    /// The keys that were written more than once, each one time.
    public private(set) var repeated: [Str] = []
    private var values: [Str: JSONValue] = [:]

    public init() {}
    public init(dictionaryLiteral elements: (Str, JSONValue)...) { for (key, value) in elements { add(key, value) } }

    public mutating func add(_ key: Str, _ value: JSONValue) {
        if values.updateValue(value, forKey: key) == nil {
            keys.append(key)
        } else if !repeated.contains(key) {
            repeated.append(key)
        }
    }

    public subscript(_ key: Str) -> JSONValue? { values[key] }
}

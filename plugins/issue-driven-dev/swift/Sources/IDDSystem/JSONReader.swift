import IDDText

/// `json.JSONDecodeError`, and the `ValueError` for an integer with too many digits
public struct JSONFailure: PythonError, Equatable {
    public let typeName: Str
    public let message: Str

    init(_ reason: Str, in text: Str, at place: Int) {
        let before = text[0..<place]
        let line = before.units.count { $0 == 0x0A } + 1
        let column = place - (before.units.lastIndex(of: 0x0A) ?? -1)
        typeName = "JSONDecodeError"
        message = "\(reason): line \(line) column \(column) (char \(place))"
    }

    init(digits: Int) {
        typeName = "ValueError"
        message = "Exceeds the limit (4300 digits) for integer string conversion: value has \(digits) digits; "
            + "use sys.set_int_max_str_digits() to increase the limit"
    }
}

/// `RecursionError` of `json`
public struct JSONDepthFailure: PythonError, Equatable {
    let kind: Str
    public var typeName: Str { "RecursionError" }
    public var message: Str { "maximum recursion depth exceeded while decoding a JSON \(kind) from a unicode string" }
}

/// Reads JSON as `json` of Python 3.12 does, with its errors: `NaN` and `Infinity` are numbers, a lone surrogate is a
/// character, and a key may be written twice.
public struct JSONReader {
    /// How deep arrays and objects may be nested. Python has no fixed number; this one fits into the stack.
    static let depthLimit = 5000

    private let text: Str
    private var at = 0
    private var depth = 0

    /// `json.loads(text)`
    public static func read(_ text: Str) throws -> JSONValue {
        if text.units.first == 0xFEFF { throw JSONFailure("Unexpected UTF-8 BOM (decode using utf-8-sig)", in: text, at: 0) }
        var reader = JSONReader(text: text, at: 0)
        reader.skipSpace()
        let value = try reader.value()
        reader.skipSpace()
        if reader.at < text.count { throw JSONFailure("Extra data", in: text, at: reader.at) }
        return value
    }

    /// `json.JSONDecoder().raw_decode(text, start)`: the value that begins there, and the place behind it.
    public static func read(_ text: Str, from start: Int) throws -> (JSONValue, end: Int) {
        var reader = JSONReader(text: text, at: start)
        return (try reader.value(), reader.at)
    }

    private init(text: Str, at: Int) { (self.text, self.at) = (text, at) }

    private var unit: UInt32? { at < text.count ? text.units[at] : nil }

    private mutating func skipSpace() {
        while let unit, unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D { at += 1 }
    }

    private func failure(_ reason: Str, at place: Int) -> JSONFailure { JSONFailure(reason, in: text, at: place) }

    // MARK: values

    private mutating func value() throws -> JSONValue {
        guard let unit else { throw failure("Expecting value", at: at) }
        switch unit {
        case 0x22:
            at += 1
            return .string(try string())
        case 0x7B:
            at += 1
            return try nested("object") { try $0.object() }
        case 0x5B:
            at += 1
            return try nested("array") { try $0.array() }
        default: break
        }
        let words: [(Str, JSONValue)] = [
            ("null", .null), ("true", .bool(true)), ("false", .bool(false)), ("NaN", .number(.nan)),
            ("Infinity", .number(.infinity)), ("-Infinity", .number(-.infinity)),
        ]
        for (word, value) in words where word.units[0] == unit && text.units[at...].starts(with: word.units) {
            at += word.count
            return value
        }
        return try number()
    }

    private mutating func nested(_ kind: Str, _ read: (inout JSONReader) throws -> JSONValue) throws -> JSONValue {
        depth += 1
        defer { depth -= 1 }
        if depth > Self.depthLimit { throw JSONDepthFailure(kind: kind) }
        return try read(&self)
    }

    private mutating func object() throws -> JSONValue {
        var object = JSONObject()
        skipSpace()
        while unit != 0x7D || !object.keys.isEmpty {
            guard unit == 0x22 else { throw failure("Expecting property name enclosed in double quotes", at: at) }
            at += 1
            let key = try string()
            skipSpace()
            guard unit == 0x3A else { throw failure("Expecting ':' delimiter", at: at) }
            at += 1
            skipSpace()
            object.add(key, try value())
            skipSpace()
            if unit == 0x7D { break }
            guard unit == 0x2C else { throw failure("Expecting ',' delimiter", at: at) }
            at += 1
            skipSpace()
        }
        at += 1
        return .object(object)
    }

    private mutating func array() throws -> JSONValue {
        var items: [JSONValue] = []
        skipSpace()
        while unit != 0x5D || !items.isEmpty {
            items.append(try value())
            skipSpace()
            if unit == 0x5D { break }
            guard unit == 0x2C else { throw failure("Expecting ',' delimiter", at: at) }
            at += 1
            skipSpace()
        }
        at += 1
        return .array(items)
    }

    // MARK: numbers

    private mutating func skipDigits() { while let unit, 0x30...0x39 ~= unit { at += 1 } }

    private func isDigit(_ place: Int) -> Bool { place < text.count && 0x30...0x39 ~= text.units[place] }

    private mutating func number() throws -> JSONValue {
        let start = at
        if unit == 0x2D { at += 1 }
        guard isDigit(at) else {
            at = start
            throw failure("Expecting value", at: start)
        }
        if unit == 0x30 { at += 1 } else { skipDigits() }
        let end = at
        if unit == 0x2E, isDigit(at + 1) {
            at += 1
            skipDigits()
        }
        if unit == 0x65 || unit == 0x45 {
            let mark = at
            at += 1
            if unit == 0x2B || unit == 0x2D { at += 1 }
            if isDigit(at) { skipDigits() } else { at = mark }
        }
        let written = text[start..<at]
        if at > end { return .number(Double(written.description)!) }
        let digits = written.count - (written.units[0] == 0x2D ? 1 : 0)
        if digits > 4300 { throw JSONFailure(digits: digits) }
        return .integer(written == "-0" ? "0" : written)
    }

    // MARK: strings

    /// The string whose opening quote is right before this place.
    private mutating func string() throws -> Str {
        let begin = at - 1
        var out: [UInt32] = []
        while true {
            guard let unit else { throw failure("Unterminated string starting at", at: begin) }
            if unit == 0x22 {
                at += 1
                return Str(units: out)
            }
            if unit <= 0x1F { throw failure("Invalid control character at", at: at) }
            at += 1
            if unit != 0x5C {
                out.append(unit)
                continue
            }
            guard let letter = self.unit else { throw failure("Unterminated string starting at", at: begin) }
            if letter == 0x75 {
                out.append(try escapedUnit())
                continue
            }
            guard let meant = Self.escapes[letter] else { throw failure("Invalid \\escape", at: at - 1) }
            out.append(meant)
            at += 1
        }
    }

    private static let escapes: [UInt32: UInt32] = [
        0x22: 0x22, 0x5C: 0x5C, 0x2F: 0x2F, 0x62: 0x08, 0x66: 0x0C, 0x6E: 0x0A, 0x72: 0x0D, 0x74: 0x09,
    ]

    /// `uXXXX`, and the `\uXXXX` behind it when the two are a pair
    private mutating func escapedUnit() throws -> UInt32 {
        let first = try fourDigits(at + 1)
        at += 5
        guard 0xD800...0xDBFF ~= first, at + 6 < text.count, text.units[at] == 0x5C, text.units[at + 1] == 0x75 else {
            return first
        }
        let second = try fourDigits(at + 2)
        guard 0xDC00...0xDFFF ~= second else { return first }
        at += 6
        return 0x10000 + (first - 0xD800) << 10 + (second - 0xDC00)
    }

    private func fourDigits(_ start: Int) throws -> UInt32 {
        // The text must go on behind the digits: at least the closing quote is missing otherwise.
        guard start + 4 < text.count else { throw failure("Invalid \\uXXXX escape", at: start - 1) }
        var value: UInt32 = 0
        for unit in text.units[start..<start + 4] {
            guard unit < 0x80, let digit = Character(Unicode.Scalar(unit)!).hexDigitValue else {
                throw failure("Invalid \\uXXXX escape", at: start - 1)
            }
            value = value << 4 | UInt32(digit)
        }
        return value
    }
}

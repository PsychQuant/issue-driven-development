import CPCRE2

/// What a pattern can answer instead of a result. None of them may be read as "no match".
public enum PatternError: Error, Equatable, CustomStringConvertible {
    /// The pattern is not one `re` of Python 3.12 accepts, or uses a form this layer does not translate.
    case invalid(reason: String, offset: Int)
    /// The engine gave up at a limit.
    case limit(name: String, value: UInt32)
    /// The engine failed in another way.
    case engine(code: Int32, message: String)

    public var description: String {
        switch self {
        case .invalid(let reason, let offset): "pattern: \(reason) at \(offset)"
        case .limit(let name, let value): "pattern: the \(name) limit of \(value) was reached; the answer is not known"
        case .engine(let code, let message): "pattern: engine error \(code): \(message)"
        }
    }
}

/// One group of a match: its text, and its place counted in Unicode scalars, as `span()` counts.
public struct PatternGroup: Equatable, Sendable {
    public let text: String
    public let range: Range<Int>

    public static func == (left: Self, right: Self) -> Bool {
        left.range == right.range && Text.same(left.text, right.text)
    }
}

public struct PatternMatch: Sendable {
    /// Group 0 is the whole match. A group that took no part is nil.
    public let groups: [PatternGroup?]
    let names: [String: Int]

    public var text: String { groups[0]!.text }
    public var range: Range<Int> { groups[0]!.range }

    /// The group with this name; nil when it took no part. A name the pattern does not have stops the program, as
    /// `KeyError` does.
    public subscript(name: String) -> PatternGroup? {
        guard let number = names[name] else { preconditionFailure("no group is named \(name)") }
        return groups[number]
    }
}

/// A pattern in the syntax of Python's `re`, with the matches of Python 3.12. Only characters that Unicode got after
/// version 15.0 can give others; see `PatternTranslator`.
///
/// PCRE2 does the matching. `PatternTranslator` writes the pattern in its syntax first, because the two differ in what
/// some forms mean, and refuses every form it does not know.
public final class Pattern: @unchecked Sendable {  // the compiled code is only read after `init`
    /// Enough for every text a helper reads; a pattern that needs more backtracks without end.
    public static let defaultMatchLimit: UInt32 = 10_000_000

    private let code: OpaquePointer
    private let names: [String: Int]
    private let matchLimit: UInt32

    public init(_ pattern: String, matchLimit: UInt32 = Pattern.defaultMatchLimit) throws {
        let translated = try PatternTranslator.translate(pattern)
        guard let context = pcre2_compile_context_create_8(nil) else { throw PatternError.outOfMemory }
        defer { pcre2_compile_context_free_8(context) }
        pcre2_set_newline_8(context, UInt32(PCRE2_NEWLINE_LF))

        let bytes = Array(translated.pattern.utf8)
        // ALT_CIRCUMFLEX: with (?m), `^` also matches after a line feed that ends the text.
        // Without the automatic possessive quantifiers: with them PCRE2 10.50 misses matches, such as the one of
        // `\r*(?>((d))*)\W` in a carriage return.
        let options = UInt32(PCRE2_UTF) | UInt32(PCRE2_ALT_CIRCUMFLEX) | UInt32(PCRE2_NEVER_BACKSLASH_C)
            | UInt32(PCRE2_NO_AUTO_POSSESS)
        var error: Int32 = 0
        var offset = 0
        guard let code = pcre2_compile_8(bytes, bytes.count, options, &error, &offset, context) else {
            throw PatternError.engine(code: error, message: engineMessage(error))
        }
        self.code = code
        self.names = translated.names
        self.matchLimit = matchLimit
    }

    deinit { pcre2_code_free_8(code) }

    /// Every match, like `finditer`.
    public func matches(in text: String) throws -> [PatternMatch] {
        let subject = Subject(text)
        let run = try MatchRun(code: code, matchLimit: matchLimit)
        var found: [PatternMatch] = []
        var start = 0
        var options: UInt32 = 0
        while let spans = try run.match(subject.bytes, from: start, options: options) {
            found.append(subject.match(spans, names: names))
            let whole = spans[0]!
            // The next match may be empty right behind this one, but not twice at the same place.
            options = whole.isEmpty ? UInt32(PCRE2_NOTEMPTY_ATSTART) : 0
            start = whole.upperBound
        }
        return found
    }

    /// The first match anywhere, like `search`.
    public func search(_ text: String) throws -> PatternMatch? { try one(text, options: 0) }

    /// A match that begins where the text begins, like `match`.
    public func matchAtStart(_ text: String) throws -> PatternMatch? {
        try one(text, options: UInt32(PCRE2_ANCHORED))
    }

    /// A match of the whole text, like `fullmatch`.
    public func fullMatch(_ text: String) throws -> PatternMatch? {
        try one(text, options: UInt32(PCRE2_ANCHORED) | UInt32(PCRE2_ENDANCHORED))
    }

    private func one(_ text: String, options: UInt32) throws -> PatternMatch? {
        let subject = Subject(text)
        let run = try MatchRun(code: code, matchLimit: matchLimit)
        return try run.match(subject.bytes, from: 0, options: options).map { subject.match($0, names: names) }
    }
}

extension PatternError {
    static let outOfMemory = PatternError.engine(code: PCRE2_ERROR_NOMEMORY, message: "no memory")
}

/// The text as UTF-8, and the number of scalars before each byte.
private struct Subject {
    let bytes: [UInt8]
    let scalarsBefore: [Int]

    init(_ text: String) {
        bytes = Array(text.utf8)
        var counts: [Int] = []
        counts.reserveCapacity(bytes.count + 1)
        var count = 0
        for byte in bytes {
            counts.append(count)
            if byte & 0xC0 != 0x80 { count += 1 }
        }
        counts.append(count)
        // A continuation byte is never the edge of a group, so its count is not used.
        scalarsBefore = counts
    }

    func match(_ spans: [Range<Int>?], names: [String: Int]) -> PatternMatch {
        let groups = spans.map { span in
            span.map {
                PatternGroup(
                    text: String(decoding: bytes[$0], as: UTF8.self),
                    range: scalarsBefore[$0.lowerBound]..<scalarsBefore[$0.upperBound])
            }
        }
        return PatternMatch(groups: groups, names: names)
    }
}

/// The memory one search needs.
private final class MatchRun {
    private let code: OpaquePointer
    private let data: OpaquePointer
    private let context: OpaquePointer
    private let matchLimit: UInt32

    init(code: OpaquePointer, matchLimit: UInt32) throws {
        guard let data = pcre2_match_data_create_from_pattern_8(code, nil) else { throw PatternError.outOfMemory }
        guard let context = pcre2_match_context_create_8(nil) else {
            pcre2_match_data_free_8(data)
            throw PatternError.outOfMemory
        }
        pcre2_set_match_limit_8(context, matchLimit)
        self.code = code
        self.data = data
        self.context = context
        self.matchLimit = matchLimit
    }

    deinit {
        pcre2_match_data_free_8(data)
        pcre2_match_context_free_8(context)
    }

    /// The byte ranges of the groups, or nil when there is no match. Everything else is an error.
    func match(_ subject: [UInt8], from start: Int, options: UInt32) throws -> [Range<Int>?]? {
        // A Swift string is valid UTF-8, so the engine need not look at the whole text again for each match.
        let options = options | UInt32(PCRE2_NO_UTF_CHECK)
        let result = pcre2_match_8(code, subject, subject.count, start, options, data, context)
        switch result {
        case PCRE2_ERROR_NOMATCH: return nil
        case PCRE2_ERROR_MATCHLIMIT: throw PatternError.limit(name: "match", value: matchLimit)
        case ...0: throw PatternError.engine(code: result, message: engineMessage(result))
        default: break
        }
        let edges = pcre2_get_ovector_pointer_8(data)!
        return (0..<Int(pcre2_get_ovector_count_8(data))).map { group in
            let (lower, upper) = (edges[2 * group], edges[2 * group + 1])
            return lower == -1 ? nil : lower..<upper  // -1 is PCRE2_UNSET
        }
    }
}

private func engineMessage(_ code: Int32) -> String {
    var buffer = [UInt8](repeating: 0, count: 256)
    let length = pcre2_get_error_message_8(code, &buffer, buffer.count)
    return length < 0 ? "unknown" : String(decoding: buffer[..<Int(length)], as: UTF8.self)
}

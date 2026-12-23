/// A match in a `Str`.
public struct StrMatch: Sendable {
    public let match: PatternMatch
    private let subject: Str

    init(_ match: PatternMatch, in subject: Str) { (self.match, self.subject) = (match, subject) }

    public var range: Range<Int> { match.range }

    /// `match.group(number)`, or nil when the group took no part.
    public func group(_ number: Int) -> Str? { match.groups[number].map { subject[$0.range] } }

    /// `match.group(number)` for a group that is part of every match.
    public subscript(_ number: Int) -> Str { group(number)! }
}

/// Patterns on `Str`. A lone surrogate is matched as U+10FFFF, which has the same place in every class of `re`: it is
/// no letter, no digit, no space and no line end, and no pattern of a program names it. The groups are cut out of the
/// text itself, so they hold the surrogate.
extension Pattern {
    private static let standIn: Unicode.Scalar = "\u{10FFFF}"

    private static func string(_ text: Str) -> String {
        var scalars = String.UnicodeScalarView()
        for unit in text.units { scalars.append(Unicode.Scalar(unit) ?? standIn) }
        return String(scalars)
    }

    /// A pattern that is made of text a program read; see `Str.escapedForPattern`.
    public convenience init(_ pattern: Str) throws { try self.init(Self.string(pattern)) }

    /// `pattern.finditer(text)`
    public func matches(in text: Str) throws -> [StrMatch] {
        try matches(in: Self.string(text)).map { StrMatch($0, in: text) }
    }
    /// `pattern.search(text)`
    public func search(_ text: Str) throws -> StrMatch? { try search(Self.string(text)).map { StrMatch($0, in: text) } }
    /// `pattern.match(text)`
    public func matchAtStart(_ text: Str) throws -> StrMatch? {
        try matchAtStart(Self.string(text)).map { StrMatch($0, in: text) }
    }
    /// `pattern.fullmatch(text)`
    public func fullMatch(_ text: Str) throws -> StrMatch? {
        try fullMatch(Self.string(text)).map { StrMatch($0, in: text) }
    }

    /// `pattern.sub(replacement, text)`
    public func replace(in text: Str, with replacement: (StrMatch) throws -> Str) throws -> Str {
        var out: Str = .empty
        var end = 0
        for match in try matches(in: text) {
            out += text[end..<match.range.lowerBound] + (try replacement(match))
            end = match.range.upperBound
        }
        return out + text.from(end)
    }

    /// `pattern.split(text)` for a pattern without a group that never matches nothing
    public func split(_ text: Str) throws -> [Str] { try splitKeeping(text).map(\.part) }

    /// The parts, and what was matched behind each of them; nothing behind the last one.
    public func splitKeeping(_ text: Str) throws -> [(part: Str, end: Str)] {
        var parts: [(part: Str, end: Str)] = []
        var start = 0
        for match in try matches(in: text) {
            parts.append((text[start..<match.range.lowerBound], match[0]))
            start = match.range.upperBound
        }
        return parts + [(text.from(start), .empty)]
    }
}

extension Str {
    /// `re.escape(text)`
    public var escapedForPattern: Str {
        let special = Set(#"()[]{}?*+-|^$\.&~# "#.unicodeScalars.map(\.value) + [0x09, 0x0A, 0x0B, 0x0C, 0x0D])
        return Str(units: units.flatMap { special.contains($0) ? [0x5C, $0] : [$0] })
    }
}

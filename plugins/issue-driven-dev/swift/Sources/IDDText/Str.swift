/// A string as Python has it: a row of code points. It is not a Swift `String`, for two reasons.
///
/// - A name of a file that is not UTF-8, and `"\ud800"` in JSON, become a string with a lone surrogate in Python. A
///   Swift string cannot hold one, and puts U+FFFD there.
/// - Swift compares, sorts and hashes strings by canonical equivalence and counts grapheme clusters. Python does all of
///   that by code point: `é` and `e` with a combining accent are two keys of a dictionary.
///
/// The methods have the meaning of the method of Python's `str` they are named after.
public struct Str: Hashable, Sendable {
    public var units: [UInt32]

    public init(units: [UInt32]) { self.units = units }
    public init(_ units: ArraySlice<UInt32>) { self.units = Array(units) }
    public init(_ text: String) { units = text.unicodeScalars.map(\.value) }
    public init(_ number: Int) { self.init(String(number)) }

    public static let empty = Str(units: [])

    public var count: Int { units.count }
    public var isEmpty: Bool { units.isEmpty }

    /// `text[a:b]` for 0 <= a: an end behind the text is its end.
    public subscript(_ range: Range<Int>) -> Str {
        let lower = min(range.lowerBound, count)
        return Str(units[lower..<max(lower, min(range.upperBound, count))])
    }

    /// `text[n:]`
    public func from(_ start: Int) -> Str { self[start..<max(start, count)] }

    /// `text[:n]`
    public func prefix(_ length: Int) -> Str { self[0..<length] }

    public static func + (left: Str, right: Str) -> Str { Str(units: left.units + right.units) }
    public static func += (left: inout Str, right: Str) { left.units += right.units }

    static func isSurrogate(_ unit: UInt32) -> Bool { 0xD800...0xDFFF ~= unit }
    static func isEscapedByte(_ unit: UInt32) -> Bool { 0xDC80...0xDCFF ~= unit }
}

extension Str: Comparable {
    public static func < (left: Str, right: Str) -> Bool { left.units.lexicographicallyPrecedes(right.units) }
}

extension Str: ExpressibleByStringInterpolation {
    public init(stringLiteral value: String) { self.init(value) }
    public init(stringInterpolation: StringInterpolation) { units = stringInterpolation.units }

    public struct StringInterpolation: StringInterpolationProtocol {
        var units: [UInt32] = []
        public init(literalCapacity: Int, interpolationCount: Int) { units.reserveCapacity(literalCapacity) }
        public mutating func appendLiteral(_ literal: String) { units += literal.unicodeScalars.map(\.value) }
        public mutating func appendInterpolation(_ value: Str) { units += value.units }
        public mutating func appendInterpolation(_ value: String) { appendLiteral(value) }
        public mutating func appendInterpolation(_ value: some FixedWidthInteger) { appendLiteral(String(value)) }
    }
}

extension Str: CustomStringConvertible {
    /// For messages of tests and of the program itself. A lone surrogate becomes U+FFFD: never write this to a file.
    public var description: String {
        var text = String.UnicodeScalarView()
        for unit in units { text.append(Unicode.Scalar(unit) ?? "\u{FFFD}") }
        return String(text)
    }
}

extension Sequence<Str> {
    /// `separator.join(parts)`
    public func joined(_ separator: Str) -> Str {
        var out: [UInt32] = []
        for (index, part) in enumerated() {
            if index > 0 { out += separator.units }
            out += part.units
        }
        return Str(units: out)
    }
}

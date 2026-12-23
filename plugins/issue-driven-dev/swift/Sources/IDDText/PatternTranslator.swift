/// Writes a pattern of Python's `re` in the syntax of PCRE2.
///
/// The same characters mean different things in the two: `\Z`, `\v`, `\b`, `\w`, `\s`, `(*…)`, `[[:…:]]` and more. None
/// of them fails; they match something else. So this reads the pattern the way Python's own parser does and writes each
/// part anew. The forms it knows are a closed list, and every other form is an error:
///
/// - characters, `.`, `^`, `$`, `|`
/// - `*`, `+`, `?`, `{m}`, `{m,}`, `{,n}`, `{m,n}`, each also with `?` or `+` behind it
/// - `[…]` and `[^…]` with characters, ranges and `\w \W \d \D \s \S`
/// - `(…)`, `(?:…)`, `(?P<name>…)`, `(?=…)`, `(?!…)`, `(?<=…)`, `(?<!…)`, `(?>…)`, `(?#…)`
/// - the flags `i`, `m`, `s`, for the whole pattern at its start or for a group: `(?i)`, `(?i:…)`, `(?-i:…)`
/// - `\1` to `\99` and `(?P=name)`
/// - `\A \Z \b \B \w \W \d \D \s \S`, `\a \f \n \r \t \v`, `\xhh`, `\uhhhh`, `\Uhhhhhhhh`, octal escapes, and a
///   backslash before any character that is not an ASCII letter or digit
struct PatternTranslator {
    struct Result {
        let pattern: String
        let names: [String: Int]
    }

    static func translate(_ pattern: String) throws -> Result {
        var translator = PatternTranslator(pattern)
        try translator.alternatives(depth: 0)
        return Result(pattern: translator.output, names: translator.names)
    }

    /// What stands before a quantifier.
    private enum Previous { case nothing, item, repeated }

    private let source: [Unicode.Scalar]
    private var position = 0
    private var output = ""
    /// How much of the output is flags for the whole pattern. Python allows more of them only right behind.
    private var flagsLength = 0
    private var ignoreCase = false
    private var groupCount = 0
    private var openGroups: Set<Int> = []
    private var names: [String: Int] = [:]

    private init(_ pattern: String) { source = Array(pattern.unicodeScalars) }

    // MARK: Reading

    private var next: Unicode.Scalar? { position < source.count ? source[position] : nil }

    private mutating func take() -> Unicode.Scalar? {
        guard let scalar = next else { return nil }
        position += 1
        return scalar
    }

    private mutating func take(_ scalar: Unicode.Scalar) -> Bool {
        guard next == scalar else { return false }
        position += 1
        return true
    }

    private mutating func take(while condition: (Unicode.Scalar) -> Bool) -> String {
        var taken = String.UnicodeScalarView()
        while let scalar = next, condition(scalar) {
            taken.append(scalar)
            position += 1
        }
        return String(taken)
    }

    private func invalid(_ reason: String) -> PatternError { .invalid(reason: reason, offset: position) }

    // MARK: Groups and sequences

    private mutating func alternatives(depth: Int) throws {
        guard depth <= 200 else { throw invalid("too many nested groups") }
        var previous = Previous.nothing
        while let scalar = take() {
            switch scalar {
            case ")":
                guard depth > 0 else { throw invalid("unbalanced parenthesis") }
                position -= 1
                return
            case "|":
                output += "|"
                previous = .nothing
            case "^", "$":
                output.unicodeScalars.append(scalar)
                previous = .nothing  // Python refuses `^*`
            case ".":
                output += "."
                previous = .item
            case "*", "+", "?", "{":
                previous = try quantifier(scalar, after: previous)
            case "(":
                previous = try group(depth: depth) ?? previous
            case "[":
                try characterClass()
                previous = .item
            case "\\":
                previous = try escape()
            default:
                literal(scalar)
                previous = .item
            }
        }
        guard depth == 0 else { throw invalid("missing ), unterminated subpattern") }
    }

    private mutating func quantifier(_ scalar: Unicode.Scalar, after previous: Previous) throws -> Previous {
        var written = String(scalar)
        if scalar == "{" {
            guard let bounds = try bounds() else {
                literal("{")  // `{` that begins no quantifier is a character
                return .item
            }
            written = bounds
        }
        switch previous {
        case .nothing: throw invalid("nothing to repeat")
        case .repeated: throw invalid("multiple repeat")
        case .item: break
        }
        output += written
        if take("?") { output += "?" } else if take("+") { output += "+" }
        return .repeated
    }

    /// The bounds behind a `{` that was read, or nil, with nothing read, when they are no bounds.
    private mutating func bounds() throws -> String? {
        let start = position
        let isDigit = { (scalar: Unicode.Scalar) in ("0"..."9").contains(scalar) }
        let low = take(while: isDigit)
        let hasComma = take(",")
        let high = hasComma ? take(while: isDigit) : low
        guard take("}"), hasComma || !low.isEmpty else {
            position = start
            return nil
        }
        let least = low.isEmpty ? 0 : Int(low)
        let most = high.isEmpty ? Int.max : Int(high)
        guard let least, let most, least <= most else { throw invalid("bad repeat interval") }
        if high.isEmpty { return "{\(least),}" }
        return "{\(least),\(most)}"
    }

    /// Reads a group behind its `(`. Nil when it is no item: a comment or flags for the whole pattern.
    private mutating func group(depth: Int) throws -> Previous? {
        var number: Int?
        let outerIgnoreCase = ignoreCase
        if take("?") {
            switch take() {
            case ":": output += "(?:"
            case "=": output += "(?="
            case "!": output += "(?!"
            case ">": output += "(?>"
            case "<":
                switch take() {
                case "=": output += "(?<="
                case "!": output += "(?<!"
                default: throw invalid("unknown extension ?<")
                }
            case "#":
                _ = take(while: { $0 != ")" })
                guard take(")") else { throw invalid("missing ), unterminated comment") }
                return nil
            case "P":
                switch take() {
                case "<":
                    let name = try groupName(until: ">")
                    guard names[name] == nil else { throw invalid("redefinition of group name \(name)") }
                    number = groupCount + 1
                    names[name] = number
                    output += "(?P<\(name)>"
                case "=":
                    let name = try groupName(until: ")")
                    guard let group = names[name] else { throw invalid("unknown group name \(name)") }
                    try reference(to: group)
                    return .item
                default: throw invalid("unknown extension ?P")
                }
            default:
                position -= 1
                guard try flags() else { return nil }
            }
        } else {
            number = groupCount + 1
            output += "("
        }
        if let number {
            groupCount = number
            openGroups.insert(number)
        }
        try alternatives(depth: depth + 1)
        guard take(")") else { throw invalid("missing ), unterminated subpattern") }
        output += ")"
        if let number { openGroups.remove(number) }
        ignoreCase = outerIgnoreCase
        return .item
    }

    /// Reads flags. True when they are those of a group that now begins; false when they are for the whole pattern.
    private mutating func flags() throws -> Bool {
        let isLetter = { (scalar: Unicode.Scalar) in ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar) }
        let on = take(while: isLetter)
        let off = take("-") ? take(while: isLetter) : nil
        guard (on + (off ?? "")).allSatisfy({ "ims".contains($0) }) else { throw invalid("flags other than i, m, s") }
        guard off != "", !(on + (off ?? "")).isEmpty else { throw invalid("missing flag") }
        guard on.allSatisfy({ !(off ?? "").contains($0) }) else { throw invalid("flag turned on and off") }

        let forGroup = take(":")
        if !forGroup {
            guard off == nil, take(")") else { throw invalid("missing : or )") }
            guard output.utf8.count == flagsLength else { throw invalid("global flags not at the start of the expression") }
        }
        if on.contains("i") { ignoreCase = true }
        if off?.contains("i") == true { ignoreCase = false }
        output += "(?" + on + (off.map { "-" + $0 } ?? "") + (forGroup ? ":" : ")")
        if !forGroup { flagsLength = output.utf8.count }
        return forGroup
    }

    private mutating func groupName(until end: Unicode.Scalar) throws -> String {
        let name = take(while: { $0 != end })
        guard take(end) else { throw invalid("missing \(end), unterminated name") }
        let isName = name.unicodeScalars.enumerated().allSatisfy { index, scalar in
            scalar.isASCIILetter || scalar == "_" || (index > 0 && ("0"..."9").contains(scalar))
        }
        guard !name.isEmpty, isName else { throw invalid("bad character in group name") }
        return name
    }

    private mutating func reference(to group: Int) throws {
        guard group <= groupCount else { throw invalid("invalid group reference \(group)") }
        guard !openGroups.contains(group) else { throw invalid("cannot refer to an open group") }
        output += "\\g{\(group)}"
    }

    // MARK: Characters

    private mutating func literal(_ scalar: Unicode.Scalar) {
        if ignoreCase, let others = CharacterSets.sameInPython(as: scalar) {
            output += "[" + others.map(Self.written).joined() + "]"
        } else {
            output += Self.written(scalar)
        }
    }

    /// A character that means itself in PCRE2, inside a class and outside.
    private static func written(_ scalar: Unicode.Scalar) -> String {
        let isPlain = scalar.isASCIILetter || ("0"..."9").contains(scalar) || scalar == "_"
        return isPlain ? String(scalar) : "\\x{" + String(scalar.value, radix: 16) + "}"
    }

    /// Reads what follows a backslash outside a class.
    private mutating func escape() throws -> Previous {
        guard let scalar = take() else { throw invalid("bad escape (end of pattern)") }
        switch scalar {
        case "A": output += "\\A"
        case "Z": output += "\\z"  // in PCRE2 `\Z` also matches before a line feed that ends the text
        case "b": output += "(?:(?<=\(CharacterSets.wordClass))(?!\(CharacterSets.wordClass))"
            + "|(?<!\(CharacterSets.wordClass))(?=\(CharacterSets.wordClass)))"
        case "B":  // no match in an empty text, as in Python before 3.14
            output += "(?:(?<=\(CharacterSets.wordClass))(?=\(CharacterSets.wordClass))"
                + "|(?<!\(CharacterSets.wordClass))(?!\(CharacterSets.wordClass))(?!\\A\\z))"
        case "1"..."9":
            position -= 1
            try numberEscape()
            return .item
        default:
            if let set = CharacterSets.shorthand(scalar) {
                output += "[" + set + "]"
            } else {
                literal(try characterEscape(scalar))
            }
            return .item
        }
        return .nothing
    }

    /// `\1` to `\99`, or three octal digits.
    private mutating func numberEscape() throws {
        let digits = source[position...].prefix(3).prefix { ("0"..."9").contains($0) }
        if digits.count == 3, digits.allSatisfy({ ("0"..."7").contains($0) }) {
            literal(try characterEscape(take()!))
            return
        }
        let number = String(String.UnicodeScalarView(digits.prefix(2)))
        position += number.count
        try reference(to: Int(number)!)
    }

    /// The character an escape stands for; its first scalar was read.
    private mutating func characterEscape(_ scalar: Unicode.Scalar) throws -> Unicode.Scalar {
        switch scalar {
        case "a": return "\u{07}"
        case "f": return "\u{0C}"
        case "n": return "\n"
        case "r": return "\r"
        case "t": return "\t"
        case "v": return "\u{0B}"
        case "x": return try hexadecimal(digits: 2)
        case "u": return try hexadecimal(digits: 4)
        case "U": return try hexadecimal(digits: 8)
        case "0"..."7":
            var value = scalar.value - 48
            for _ in 0..<2 {
                guard let digit = next, ("0"..."7").contains(digit) else { break }
                value = value * 8 + digit.value - 48
                position += 1
            }
            guard value <= 0o377 else { throw invalid("octal escape outside of range 0-0o377") }
            return Unicode.Scalar(value)!
        default:
            guard !scalar.isASCIILetter, !("0"..."9").contains(scalar) else {
                throw invalid("bad escape \\\(scalar)")
            }
            return scalar
        }
    }

    private mutating func hexadecimal(digits count: Int) throws -> Unicode.Scalar {
        let digits = source[position...].prefix(count)
        guard digits.count == count, digits.allSatisfy(\.properties.isASCIIHexDigit),
            let value = UInt32(String(String.UnicodeScalarView(digits)), radix: 16),
            let scalar = Unicode.Scalar(value)
        else { throw invalid("incomplete or bad hexadecimal escape") }
        position += count
        return scalar
    }

    // MARK: Character classes

    private enum ClassPart {
        case range(Unicode.Scalar, Unicode.Scalar)
        case shorthand(String)

        func holds(anyOf scalars: [Unicode.Scalar]) -> Bool {
            guard case .range(let first, let last) = self else { return false }
            return scalars.contains { (first...last).contains($0) }
        }
    }

    /// Reads a class behind its `[`.
    private mutating func characterClass() throws {
        let isNegated = take("^")
        var parts: [ClassPart] = []
        while true {
            if !parts.isEmpty, take("]") { break }
            let low = try classMember()
            guard take("-") else {
                parts.append(low)
                continue
            }
            if take("]") {
                parts += [low, .range("-", "-")]
                break
            }
            guard case .range(let first, _) = low, case .range(let last, _) = try classMember(), first <= last else {
                throw invalid("bad character range")
            }
            parts.append(.range(first, last))
        }

        if ignoreCase {
            for equal in CharacterSets.sameOnlyInPython where parts.contains(where: { $0.holds(anyOf: equal) }) {
                parts += equal.map { .range($0, $0) }
            }
        }
        output += isNegated ? "[^" : "["
        for part in parts {
            switch part {
            case .shorthand(let set): output += set
            case .range(let first, let last) where first == last: output += Self.written(first)
            case .range(let first, let last): output += Self.written(first) + "-" + Self.written(last)
            }
        }
        output += "]"
    }

    private mutating func classMember() throws -> ClassPart {
        guard var scalar = take() else { throw invalid("unterminated character set") }
        if scalar == "\\" {
            guard let escaped = take() else { throw invalid("unterminated character set") }
            if let set = CharacterSets.shorthand(escaped) { return .shorthand(set) }
            scalar = escaped == "b" ? "\u{08}" : try characterEscape(escaped)
        }
        return .range(scalar, scalar)
    }
}

extension Unicode.Scalar {
    fileprivate var isASCIILetter: Bool { ("a"..."z").contains(self) || ("A"..."Z").contains(self) }
}

/// The sets of characters Python means, written for the inside of a PCRE2 class.
private enum CharacterSets {
    static let word = #"\p{L}\p{N}_"#
    static let wordClass = "[" + word + "]"
    /// Everything but `word`: a class cannot hold a negated class. The code points at the end are those of category Pc
    /// without the low line.
    static let notWord =
        #"\p{M}\p{S}\p{Z}\p{C}\p{Pd}\p{Ps}\p{Pe}\p{Pi}\p{Pf}\p{Po}"#
        + #"\x{203f}\x{2040}\x{2054}\x{fe33}\x{fe34}\x{fe4d}-\x{fe4f}\x{ff3f}"#
    /// `str.isspace`, which also holds U+001C to U+001F.
    static let space =
        #"\x{9}-\x{d}\x{1c}-\x{20}\x{85}\x{a0}\x{1680}\x{2000}-\x{200a}\x{2028}\x{2029}\x{202f}\x{205f}\x{3000}"#
    static let notSpace =
        #"\x{0}-\x{8}\x{e}-\x{1b}\x{21}-\x{84}\x{86}-\x{9f}\x{a1}-\x{167f}\x{1681}-\x{1fff}\x{200b}-\x{2027}"#
        + #"\x{202a}-\x{202e}\x{2030}-\x{205e}\x{2060}-\x{2fff}\x{3001}-\x{10ffff}"#

    static func shorthand(_ letter: Unicode.Scalar) -> String? {
        switch letter {
        case "w": word
        case "W": notWord
        case "d": #"\p{Nd}"#
        case "D": #"\P{Nd}"#
        case "s": space
        case "S": notSpace
        default: nil
        }
    }

    /// Characters Python takes for the same when it ignores case and PCRE2 does not.
    static let sameOnlyInPython: [[Unicode.Scalar]] = [["i", "I", "\u{130}", "\u{131}"]]

    static func sameInPython(as scalar: Unicode.Scalar) -> [Unicode.Scalar]? {
        sameOnlyInPython.first { $0.contains(scalar) }
    }
}

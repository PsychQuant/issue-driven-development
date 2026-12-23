import Foundation
import IDDText
import Testing

private let package = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()

/// One question and the answer of Python; `matches` is nil when Python refuses the pattern.
struct Row: Decodable, CustomTestStringConvertible {
    let operation: String
    let pattern: String
    let text: String
    let matches: [[[Int]?]]?

    var testDescription: String { "\(operation) \(pattern.debugDescription)" }

    static let all: [Row] = {
        let file = package.appending(path: "Tests/fixtures/python-text.json")
        return try! JSONDecoder().decode([Row].self, from: Data(contentsOf: file))
    }()

    func answer() throws -> [[[Int]?]] {
        let pattern = try Pattern(pattern)
        let found: [PatternMatch] =
            switch operation {
            case "finditer": try pattern.matches(in: text)
            case "search": try pattern.search(text).map { [$0] } ?? []
            case "match": try pattern.matchAtStart(text).map { [$0] } ?? []
            case "fullmatch": try pattern.fullMatch(text).map { [$0] } ?? []
            default: throw CocoaError(.coderInvalidValue)
            }
        return found.map { match in
            match.groups.map { group in group.map { [$0.range.lowerBound, $0.range.upperBound] } }
        }
    }
}

@Suite("The text layer answers as Python does")
struct PythonTextTests {
    // spec-example: port-parity / patterns and their matches
    @Test("A row of python-text.json", arguments: Row.all)
    func row(_ row: Row) throws {
        if let matches = row.matches {
            #expect(try row.answer() == matches)
        } else {
            #expect(throws: PatternError.self) { try row.answer() }
        }
    }

    @Test("The table was read")
    func tableIsThere() {
        #expect(Row.all.count > 150)
        #expect(Row.all.contains { $0.matches == nil })
    }

    // spec-example: port-parity / lines and equality
    @Test("Lines end at a line feed only", arguments: [
        ("a\r\nb", ["a\r", "b"]),
        ("a\n", ["a", ""]),
        ("", [""]),
        ("a\rb\u{2028}c\u{85}d", ["a\rb\u{2028}c\u{85}d"]),
        ("\n\u{301}", ["", "\u{301}"]),
    ])
    func lines(text: String, expected: [String]) {
        #expect(Text.lines(text).map { Array($0.utf8) } == expected.map { Array($0.utf8) })
    }

    @Test("Two texts are the same only with the same scalars")
    func same() {
        #expect(!Text.same("\u{E9}", "e\u{301}"))
        #expect(Text.same("\u{E9}\r\n", "\u{E9}\r\n"))
        #expect(!Text.same("a", "ab"))
    }

    @Test("A group has the text of its span")
    func groupText() throws {
        let match = try #require(try Pattern(#"(?P<word>\w+)(?P<end>\r)?(?P<none>x)?"#).search("  中é\r\n"))
        #expect(Text.same(match["word"]!.text, "中é"))
        #expect(match["word"]!.range == 2..<4)
        #expect(Text.same(match["end"]!.text, "\r"))
        #expect(match["none"] == nil)
        #expect(match.range == 2..<5)
    }

    // The difference that is known: Python 3.12 has Unicode 15.0. It is no row of the table, because later versions of
    // Python agree with this layer.
    @Test("A character that is newer than Unicode 15.0 is a letter here")
    func newerThanPython() throws {
        #expect(try Pattern(#"\w"#).search("\u{2EBF0}") != nil)
    }

    // spec-example: port-parity / the limit
    @Test("A pattern that reaches the limit is an error, for every operation")
    func limit() throws {
        let pattern = try Pattern("(a+)+$", matchLimit: 1000)
        let text = String(repeating: "a", count: 40) + "b"
        let expected = PatternError.limit(name: "match", value: 1000)
        #expect(throws: expected) { try pattern.matches(in: text) }
        #expect(throws: expected) { try pattern.search(text) }
        #expect(throws: expected) { try pattern.matchAtStart(text) }
        #expect(throws: expected) { try pattern.fullMatch(text) }
        #expect(expected.description.contains("1000"))
    }

    // spec-example: port-parity / patterns that are an error
    @Test("Forms of Python this layer does not have are refused, not taken for something else", arguments: [
        "(?x)a b", "(?a)\\w", "(?L)a", "(?u)a", "(a)(?(1)b|c)", "\\N{DIGIT ONE}",
        // PCRE2 gives other matches for these
        "(a??){0,2}", "(?:\\b|a){0,2}", "(|a){1,3}", "(a*){,2}", "(?:a?b*){0,2}?", "(?=a){0,2}", "((a?)){0,2}",
        "(?i)(s)\\1", "(?i:(?P<a>s)(?P=a))",
        // An item that can match nothing, without an upper bound
        "(?:()|b\\1)+", "(?:()|\\w\\1)+", "(?:()|b)+?", "(?:(?P<x>x?)|b)+?c", "(a?)*b", "(|a)+", "(a?){2}", "(?:a*){2,}",
        // `+` behind the quantifier of a group
        "(?:a+){2}+", "(a+){2,}+", "(?:\\w+){2}+", "(?:a|ab){2}+", "(?:(||[ab])a+|b)++",
        // Zero times, and a reference in a look-behind
        "(?=(\\w|a){0}?)", "(a){0}", "(a){,0}b", "(a)(?<=\\1)",
    ])
    func unsupported(pattern: String) {
        #expect(throws: PatternError.self) { try Pattern(pattern) }
    }
}

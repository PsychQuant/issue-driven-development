import Foundation
import IDDText
import Testing

@Suite("The patterns of spec-change")
struct PatternTests {
    private struct Row: Decodable { let operation, pattern, text: String }

    /// The table that was compared with Python, and the patterns of the source
    private static func read() throws -> (rows: [Row], patterns: [String], count: Int) {
        let package = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let table = try Data(contentsOf: package.appending(path: "Tests/fixtures/python-text.json"))
        let source = try String(contentsOf: package.appending(path: "Sources/IDDSpecChange/Patterns.swift"), encoding: .utf8)
        return (
            try JSONDecoder().decode([Row].self, from: table),
            try Pattern(##"= pattern\(\s*#"(.*?)"#\)"##).matches(in: source).map { $0.groups[1]!.text },
            source.components(separatedBy: "= pattern(").count - 1)
    }

    // spec-example: port-parity / a pattern that is in no row
    @Test("Each one is in the table that was compared with Python")
    func areInTheTable() throws {
        let (rows, found, count) = try Self.read()
        let known = Set(rows.map { Array($0.pattern.utf8) })
        #expect(found.count == count)
        #expect(found.filter { !known.contains(Array($0.utf8)) } == [])
    }

    // spec-example: swift-executable / a line with thousands of blanks
    @Test("A long run of blanks is no work without an end")
    func longBlanks() throws {
        let (rows, found, _) = try Self.read()
        let blanks = String(repeating: " ", count: 500)
        for row in rows where found.contains(row.pattern) {
            // To try every part of the run takes 125,000 steps, and to read the text a few for each character.
            let pattern = try Pattern(row.pattern, matchLimit: 10_000)
            // Each blank in the row made a long run, and a long one between any two characters of a short row.
            var texts = [row.text.replacingOccurrences(of: " ", with: blanks)]
            if row.text.count < 40 {
                texts += row.text.indices.map { row.text[..<$0] + blanks + row.text[$0...] }
            }
            for text in texts {
                #expect(throws: Never.self, "\(row.pattern) in \(row.text)") {
                    switch row.operation {
                    case "match": _ = try pattern.matchAtStart(text)
                    case "fullmatch": _ = try pattern.fullMatch(text)
                    case "search": _ = try pattern.search(text)
                    default: _ = try pattern.matches(in: text)
                    }
                }
            }
        }
    }
}

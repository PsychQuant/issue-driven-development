import Foundation
import IDDText
import Testing

@Suite("The patterns of spec-change")
struct PatternTests {
    private struct Row: Decodable { let pattern: String }

    // spec-example: port-parity / a pattern that is in no row
    @Test("Each one is in the table that was compared with Python")
    func areInTheTable() throws {
        let package = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let table = try Data(contentsOf: package.appending(path: "Tests/fixtures/python-text.json"))
        let rows = Set(try JSONDecoder().decode([Row].self, from: table).map { Array($0.pattern.utf8) })
        let source = try String(contentsOf: package.appending(path: "Sources/IDDSpecChange/Patterns.swift"), encoding: .utf8)
        let found = try Pattern(##"= pattern\(\s*#"(.*?)"#\)"##).matches(in: source).map { $0.groups[1]!.text }
        #expect(found.count == source.components(separatedBy: "= pattern(").count - 1)
        #expect(found.filter { !rows.contains(Array($0.utf8)) } == [])
    }
}

import IDDSystem
import IDDText

/// What one delta spec says: the names under each operation, the renames, and its other `##` sections
struct Delta {
    typealias Rename = (old: Str, new: Str)

    private(set) var added: [Str] = []
    private(set) var modified: [Str] = []
    private(set) var removed: [Str] = []
    /// The lines below the heading of each added or modified requirement
    private(set) var blocks: [Str: [Str]] = [:]
    /// The same without code fences
    private(set) var plain = Ordered<[Str]>()
    /// The lines of the ADDED and MODIFIED sections
    private(set) var changed: [Str] = []
    private(set) var renames: [Rename] = []
    /// The renames that the archive does not apply
    private(set) var badRenames: [Rename] = []
    /// The titles of the sections that the archive drops
    private(set) var dropped: [Str] = []
    /// The lines of the sections that hold no requirements
    private(set) var text = Ordered<[Str]>()

    init(_ source: Str) throws {
        for (title, lines) in try Markdown.sections(source) {
            guard let operation = try Patterns.operation.matchAtStart(title)?[1].upper() else {
                if title != "Purpose" && title != "Requirements" { dropped.append(title) }
                if title != "Requirements" { text.set(title, lines) }
                continue
            }
            if operation == "RENAMED" {
                try readRenames(lines)
                continue
            }
            let found = try Requirements.read(lines.joined("\n"))
            switch operation {
            case "ADDED": added += found.keys
            case "MODIFIED": modified += found.keys
            default:
                removed += found.keys
                continue
            }
            changed += lines
            for (name, requirement) in found.entries {
                blocks[name] = Array(try Markdown.lines(requirement.block).dropFirst())
                plain.set(name, requirement.plain)
            }
        }
    }

    private mutating func readRenames(_ lines: [Str]) throws {
        var waiting: (line: Str, value: Str)?  // a FROM that has no TO yet
        func withoutPartner(_ from: (line: Str, value: Str)) throws -> Rename {
            (try Self.name(from.value), "<new name>")
        }
        for line in lines {
            guard let match = try Patterns.renameLine.matchAtStart(line) else { continue }
            if match[1] == "FROM" {
                if let waiting { badRenames.append(try withoutPartner(waiting)) }
                waiting = (line, match[2])
                continue
            }
            let from = waiting ?? ("", "")
            let rename = (old: try Self.name(from.value), new: try Self.name(match[2]))
            renames.append(rename)
            let isGood = try Patterns.goodFrom.matchAtStart(from.line.stripEnd()) != nil
                && Patterns.goodTo.matchAtStart(line.stripEnd()) != nil
            if !isGood { badRenames.append(rename) }
            waiting = nil
        }
        if let waiting { badRenames.append(try withoutPartner(waiting)) }
    }

    private static func name(_ value: Str) throws -> Str {
        try Patterns.renameName.replace(in: value.strip("` ")) { _ in .empty }.strip()
    }

    /// The delta specs below the specs/ directory of a change
    static func all(in directory: Str) throws -> [(capability: Str, path: Str, delta: Delta)] {
        let specs = Paths.join(directory, "specs")
        guard Files.isDirectory(specs) else { return [] }
        return try Files.list(specs).sorted().compactMap { capability in
            let path = Paths.join(specs, capability, "spec.md")
            return Files.isFile(path) ? (capability, path, try Delta(Files.readText(path))) : nil
        }
    }

    // MARK: comparing text

    /// Lines as compared between a delta and a main spec: without trace comments, separators and blank lines
    static func compared(_ lines: [Str]) throws -> [Str] {
        let text = try Patterns.trace.replace(in: lines.joined("\n")) { _ in .empty }
        return try Markdown.lines(text).filter { try !$0.strip().isEmpty && Patterns.thematic.matchAtStart($0) == nil }
            .map { $0.stripEnd() }
    }

    /// Are lines, as they are compared, one run of consecutive lines of the main spec?
    static func holds(_ main: [Str], _ lines: [Str]) throws -> Bool {
        let (main, wanted) = (try compared(main), try compared(lines))
        guard wanted.count <= main.count else { return false }
        return (0...main.count - wanted.count).contains { main[$0..<$0 + wanted.count].elementsEqual(wanted) }
    }
}

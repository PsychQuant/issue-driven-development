import IDDText

/// A dictionary that keeps the order in which its keys came first, as Python's does.
struct Ordered<Value> {
    private(set) var keys: [Str] = []
    private var values: [Str: Value] = [:]

    subscript(_ key: Str) -> Value? { values[key] }
    func contains(_ key: Str) -> Bool { values[key] != nil }
    var isEmpty: Bool { keys.isEmpty }
    var entries: [(key: Str, value: Value)] { keys.map { ($0, values[$0]!) } }

    mutating func set(_ key: Str, _ value: Value) {
        if values.updateValue(value, forKey: key) == nil { keys.append(key) }
    }
}

/// The parts of Markdown that the checks read: lines, code fences, `##` sections.
enum Markdown {
    static func lines(_ text: Str) throws -> [Str] { try Patterns.lineEnd.split(text) }

    /// An open code fence: its character and its length
    typealias Fence = (mark: UInt32, length: Int)

    /// The fence after this line, and whether the line itself opens or closes one.
    ///
    /// A fence opens on three or more backticks (whose info string has no backtick) or tildes, and closes only on a line
    /// of the same character, at least as long, with nothing but whitespace after it.
    static func step(_ line: Str, _ fence: Fence?) throws -> (Fence?, isFence: Bool) {
        let match = try Patterns.fence.matchAtStart(line)
        guard let fence else {
            guard let match else { return (nil, false) }
            let mark = match[1].units[0]
            if mark == 0x60, match[2].contains("`") { return (nil, false) }
            return ((mark, match[1].count), true)
        }
        if let match, match[1].units[0] == fence.mark, match[1].count >= fence.length, match[2].strip().isEmpty {
            return (nil, true)
        }
        return (fence, false)
    }

    /// The fence that is open at the end of a text
    static func fence(after text: Str, _ fence: Fence? = nil) throws -> Fence? {
        try lines(text).reduce(fence) { try step($1, $0).0 }
    }

    /// The lines, each with whether it is part of a code fence, and whether a fence is still open at the end
    static func marked(_ text: Str) throws -> (lines: [(line: Str, isFenced: Bool)], isOpen: Bool) {
        var fence: Fence?
        let marked = try lines(text).map { line in
            let wasInside = fence != nil
            let isFence: Bool
            (fence, isFence) = try step(line, fence)
            return (line, wasInside || isFence)
        }
        return (marked, fence != nil)
    }

    /// The `##` headings outside code fences with the lines below them, in file order.
    static func sections(_ text: Str) throws -> [(title: Str, lines: [Str])] {
        var out: [(title: Str, lines: [Str])] = []
        for (line, isFenced) in try marked(text).lines {
            if !isFenced, let match = try Patterns.section.matchAtStart(line) {
                out.append((match[1], []))
            } else if !out.isEmpty {
                out[out.count - 1].lines.append(line)
            }
        }
        return out
    }

    /// The same by title; of two sections with one title the last one counts.
    static func sectionsByTitle(_ text: Str) throws -> Ordered<[Str]> {
        var out = Ordered<[Str]>()
        for (title, lines) in try sections(text) { out.set(title, lines) }
        return out
    }
}

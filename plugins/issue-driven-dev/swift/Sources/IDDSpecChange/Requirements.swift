import IDDText

/// One `### Requirement:` of a spec
struct Requirement {
    /// Its text with the heading, without the blank lines and separators at its end
    let block: Str
    /// Its lines outside code fences
    let plain: [Str]
}

enum Requirements {
    /// The requirements of a spec by name.
    ///
    /// strict (the head revision): a heading meant as a requirement that does not parse as `### Requirement: <name>` is
    /// an error, not an absent requirement (verify round 1 of #480), and so is a name used twice in the capability
    /// (round 2: the second block silently replaced the first).
    ///
    /// whole: a block goes on to the next requirement or `##` heading, as Spectra's archive replaces it. Without it, as
    /// `links` reads a requirement, every heading up to the third level ends it.
    static func read(_ text: Str, strict: Bool = false, whole: Bool = false) throws -> Ordered<Requirement> {
        var found = Ordered<Requirement>()
        var open: (name: Str, lines: [Str], plain: [Str])?

        func close() throws {
            guard let done = open else { return }
            if found.contains(done.name) {
                if strict { throw Fail("the requirement \(done.name.repr) appears twice in one capability") }
                return
            }
            found.set(done.name, Requirement(block: try block(done.lines), plain: done.plain))
        }

        var fence: Markdown.Fence?
        for line in try Markdown.lines(text) {
            let wasInside = fence != nil
            let isFence: Bool
            (fence, isFence) = try Markdown.step(line, fence)
            let isFenced = wasInside || isFence
            if !isFenced {
                let heading = try Patterns.requirement.matchAtStart(line)
                if strict, try Patterns.requirementLike.matchAtStart(line) != nil, heading?[1].isEmpty ?? true {
                    throw Fail(
                        "cannot parse the requirement heading \(line.strip().repr); write it as `### Requirement: <name>`")
                }
                let end = whole ? Patterns.section : Patterns.headingToThird
                let endsBlock = try heading != nil || end.matchAtStart(line) != nil
                if endsBlock {
                    try close()
                    open = heading.map { ($0[1], [line], []) }
                    continue
                }
            }
            open?.lines.append(line)
            if !isFenced { open?.plain.append(line) }
        }
        if strict, fence != nil {
            throw Fail("a code fence opened in this spec never closes; the requirements after it would go unchecked")
        }
        try close()
        return found
    }

    /// A requirement block without the blank lines and separators (---, ***, ___) at its end.
    ///
    /// Spectra's archive appends a requirement to an existing spec as "\n\n---\n### Requirement: …". Those lines belong
    /// between blocks, not to the block before them; counting them made an untouched requirement read as changed (found
    /// on this repository's own idd-verify spec, #480).
    private static func block(_ lines: [Str]) throws -> Str {
        var lines = lines
        while let last = lines.last, try last.strip().isEmpty || Patterns.thematic.matchAtStart(last) != nil {
            lines.removeLast()
        }
        return lines.joined("\n").strip()
    }

    // MARK: lines outside code fences

    /// Example titles
    static func examples(_ lines: [Str]) throws -> [Str] {
        try lines.compactMap { try Patterns.example.matchAtStart($0)?[1].strip() }
    }

    /// Scenario titles, without the empty ones
    static func scenarios(_ lines: [Str]) throws -> [Str] {
        try lines.compactMap { try Patterns.scenario.matchAtStart($0)?[1].strip() }.filter { !$0.isEmpty }
    }

    /// The title of the Scenario that each Example stands under, by the title of the Example ("" for none)
    static func scenarioOfExamples(_ lines: [Str]) throws -> [Str: Str] {
        var out: [Str: Str] = [:]
        var scenario: Str = .empty
        for line in lines {
            if let match = try Patterns.scenario.matchAtStart(line) { scenario = match[1].strip() }
            if let match = try Patterns.example.matchAtStart(line) { out[match[1].strip()] = scenario }
        }
        return out
    }
}

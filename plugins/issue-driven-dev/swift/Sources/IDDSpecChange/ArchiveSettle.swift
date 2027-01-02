import IDDSystem
import IDDText

/// The main spec of a capability after the archive
private struct MainSpec {
    let path: Str
    let capability: Str
    let text: Str
    let delta: Delta
    /// Its text at HEAD, empty when there was no file
    let head: Str
}

extension SpecChange {
    static func archiveSettle(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(
            arguments, allowed: ["--cwd", "--change", "--issue"], required: ["--cwd", "--change", "--issue"])
        let name = try options.changeName("--change")
        guard try options.hasIssueNumber() else { throw Usage(Options.issueRule) }
        func failed(_ reason: Str) throws -> Int32 { try emit(["status": "error", "reason": .string(reason)], 2) }
        do {
            let top = try Git.top(of: options["--cwd"])
            let settle = ArchiveSettle(top: top, specs: try SpecDirectory.inWorkingTree(top), name: name)
            return try settle.run(options["--issue"])
        } catch let fail as Fail {
            return try failed(fail.message)
        } catch let error as PythonError where error is SystemFailure || error is DecodeFailure {
            return try failed(error.message)
        }
    }
}

/// The step between `spectra archive` and its commit (#557, #617, #664, #678, #913, #915)
struct ArchiveSettle {
    let top: Str
    let specs: Str
    let name: Str

    func run(_ issue: Str) throws -> Int32 {
        let archive = Paths.join(top, specs, "changes", "archive")
        let hits = try Files.isDirectory(archive)
            ? Files.list(archive).filter { try SpecChange.isArchive($0, of: name) } : []
        if hits.count != 1 || Files.isThere(Paths.join(top, specs, "changes", name)) {
            throw Fail("\(name) is not archived in this working tree (\(hits.count) archive directories)")
        }
        var mismatch: [Str] = []
        var mains: [MainSpec] = []
        var capabilities: [Str] = []
        for (capability, _, delta) in try Delta.all(in: Paths.join(archive, hits[0])) {
            let path = "\(specs)/specs/\(capability)/spec.md" as Str
            capabilities.append(capability)
            let main = try Git.bytes(of: Paths.join(top, path)).map { try Str(utf8: $0) }
            let shown = try Git.run(top, "show", "HEAD:\(path)", check: false)
            let head = shown.code == 0 ? Str(replacing: shown.output) : ""
            mismatch += try delta.mismatches(capability, main: main ?? "", head: head)
            mismatch += try delta.brokenTraces(capability, of: name, main: main ?? "", head: head)
            if let main {
                mains.append(MainSpec(path: path, capability: capability, text: main, delta: delta, head: head))
            }
        }
        if !mismatch.isEmpty { return try emit(["status": "mismatch", "mismatch": .strings(mismatch)], 1) }

        let (removed, untraced, written, missing) = try rewrite(mains, issue, day: hits[0].prefix(10))
        let restored = try putBackIgnoreLines()
        let (inside, outside) = try paths(hits[0], capabilities)
        return try emit(
            [
                "status": "ok", "removed": .strings(removed), "untraced": .strings(untraced.sorted()),
                "trace_written": .strings(written), "trace_missing": .strings(missing), "restored": .strings(restored),
                "commit": .strings(inside), "outside": .strings(outside),
            ], 0)
    }

    /// Removes the specs without a requirement and corrects the trace blocks of the others.
    private func rewrite(
        _ mains: [MainSpec], _ issue: Str, day: Str
    ) throws -> (removed: [Str], untraced: Set<Str>, written: [Str], missing: [Str]) {
        let own = try IssueFiles.of(top, issue)
        let tracked = Set(
            try Git.run(top, "ls-files", "-z").output.parts(at: 0).filter { !$0.isEmpty }.map { Str(fileSystem: $0) })
        let files = (own ?? []).intersection(tracked).sorted()
            .filter { !$0.hasPrefix(specs + "/") && Self.canBeListed($0) }
        var removed: [Str] = []
        var untraced: Set<Str> = []
        var written: [Str] = []
        var missing: [Str] = []
        for main in mains {
            let path = Paths.join(top, main.path)
            if !main.delta.removed.isEmpty, try Requirements.read(main.text).isEmpty {
                try Files.remove(path)
                let directory = Paths.directory(path)
                if try Files.list(directory).isEmpty { try Files.removeDirectory(directory) }
                removed.append(main.path)
                let all = Paths.join(top, specs, "specs")
                // git keeps no empty directory, and `links` reads a missing one as an error.
                if try Files.list(all).isEmpty { try Files.write(Paths.join(all, ".gitkeep"), []) }
                continue
            }
            let (retraced, dropped) = try retrace(main.text, own, tracked, files)
            var (text, got, without) = try settleTraces(retraced, head: main.head, main.delta, day, files)
            written += got.map { "\(main.capability) / \($0)" }
            missing += without.map { "\(main.capability) / \($0)" }
            // Spectra drops the newline at the end of a file that had one (#789).
            if main.head.hasSuffix("\n"), !text.hasSuffix("\n") { text += "\n" }
            if text != main.text {
                try Files.write(path, text.utf8())
                untraced.formUnion(dropped)
            }
        }
        return (removed, untraced, written, missing)
    }

    /// Can a path stand in a trace block? Not when it would end the comment or its line, or is not UTF-8.
    private static func canBeListed(_ path: Str) -> Bool {
        !path.contains("-->") && !path.contains("--!>")
            && !path.units.contains { $0 == 0x0A || $0 == 0x0D || 0xD800...0xDFFF ~= $0 }
    }

    /// The text with this change's trace blocks naming only files of the issue, and the paths taken out. `files` are what
    /// a block lists when none of its paths is left.
    func retrace(_ text: Str, _ own: Set<Str>?, _ tracked: Set<Str>, _ files: [Str]) throws -> (Str, Set<Str>) {
        let titles: Set<Str> = ["code:", "tests:"]
        var dropped: Set<Str> = []
        let new = try Patterns.trace.replace(in: text) { match in
            let lines = Array(match[1].split("\n").dropLast())
            if !lines.contains("source: \(name)") { return match[0] }
            let paths = lines.filter { $0.hasPrefix("  - ") }.map { $0.from(4) }
            let out = paths.filter { !(own ?? tracked).contains($0) }
            if !paths.isEmpty && out.isEmpty { return match[0] }
            dropped.formUnion(out)
            var kept = lines.filter { !($0.hasPrefix("  - ") && out.contains($0.from(4))) }
            if out.count == paths.count {  // nothing is left: name the files the issue did change
                kept = kept.filter { !titles.contains($0) } + ["code:"] + files.map { "  - \($0)" }
            }
            let last = kept.indices.filter { at in
                !titles.contains(kept[at]) || (at + 1 < kept.count && kept[at + 1].hasPrefix("  - "))
            }
            return "<!-- @trace\n" + last.map { kept[$0] }.joined("\n") + "\n-->"
        }
        return (new, dropped)
    }

    /// The trace blocks of a text that stand outside code fences (shown: also those inside), in their order, each with its
    /// `source:` line, or with the whole block when it has none
    private func traceBlocks(_ text: Str, shown: Bool = false) throws -> [(source: Str, block: Str)] {
        var fence: Markdown.Fence?
        var end = 0
        return try Patterns.trace.matches(in: text).compactMap { match in
            fence = try Markdown.fence(after: text[end..<match.range.lowerBound], fence)
            end = match.range.lowerBound
            if fence != nil && !shown { return nil }
            return (match[0].split("\n").first { $0.hasPrefix("source: ") } ?? match[0], match[0])
        }
    }

    /// The text with trace blocks, given by requirement, put in: in front of its block of this change (`own`) when the
    /// requirement has one, else behind its last line. Every other byte stays.
    private func putTraces(_ text: Str, _ blocks: Ordered<(new: [Str], own: Str?)>) throws -> Str {
        let parts = try Patterns.lineEnd.splitKeeping(text)
        let marked = try Markdown.marked(text).lines
        // for each requirement a line of it, and whether the blocks go in front of that line
        var places: [Str: (line: Int, inFront: Bool)] = [:]
        var open: Str?
        for (at, (line, isFenced)) in marked.enumerated() {
            let heading = isFenced ? nil : try Patterns.requirement.matchAtStart(line)
            // as far as Requirements.read(whole: true) reads it
            if try heading != nil || !isFenced && Patterns.section.matchAtStart(line) != nil {
                open = heading?[1]
                if let name = open, places[name] != nil { open = nil }  // of two with one name the first counts
            }
            guard let name = open, let (_, own) = blocks[name], places[name]?.inFront != true else { continue }
            if !isFenced, let own, marked[at...].prefix(own.count(of: "\n") + 1).map(\.line).joined("\n").hasPrefix(own) {
                places[name] = (at, true)
            } else if try !line.strip().isEmpty && Patterns.thematic.matchAtStart(line) == nil {
                places[name] = (at, false)
            }
        }
        var lines = parts.map(\.part)
        for (name, (new, _)) in blocks.entries {
            let (at, inFront) = places[name]!
            lines[at] = (inFront ? new + [lines[at]] : [lines[at]] + new).joined("\n\n\n")
        }
        return zip(lines, parts).map { $0 + $1.end }.joined("")
    }

    /// The text, the requirements that got a trace block, and the added or modified ones without a file in theirs with the
    /// `source:` lines of blocks that are lost
    ///
    /// A modified or renamed requirement gets back the blocks that earlier changes left at HEAD (#913); an added one is
    /// new, also under a name that was used before. An added or modified one gets a block of this change that lists
    /// `files`, when the archive wrote none (#915): Spectra writes none when the work was committed before.
    private func settleTraces(
        _ text: Str, head: Str, _ delta: Delta, _ day: Str, _ files: [Str]
    ) throws -> (Str, written: [Str], missing: [Str]) {
        let now = try Requirements.read(text, whole: true)
        let before = try Requirements.read(head, whole: true)
        let source = "source: \(name)" as Str
        let list = files.map { "  - \($0)" as Str }
        let own = (["<!-- @trace", source, "updated: \(day)", "code:"] + list + ["-->"]).joined("\n")
        let newNames = Dictionary(delta.renames.map { ($0.old, $0.new) }) { $1 }
        let oldNames = Dictionary(delta.renames.map { ($0.new, $0.old) }) { $1 }
        let changed = (delta.added + delta.modified).map { now.contains($0) ? $0 : newNames[$0]! }
        var written = Ordered<(new: [Str], own: Str?)>()
        var missing: [Str] = []
        var seen: Set<Str> = []
        for requirement in changed + delta.renames.map(\.new) where seen.insert(requirement).inserted {
            let has = try traceBlocks(now[requirement]!.block)
            var new: [Str] = []
            if !delta.added.contains(requirement), let was = before[oldNames[requirement] ?? requirement] {
                new = try traceBlocks(was.block)
                    .filter { block in block.source != source && !has.contains { $0.source == block.source } }.map(\.block)
            }
            let mine = has.filter { $0.source == source }
            if changed.contains(requirement), !files.isEmpty, mine.isEmpty {
                new.append(own)
            } else if changed.contains(requirement), files.isEmpty, !mine.contains(where: { $0.block.contains("\n  - ") }) {
                missing.append(requirement)
            }
            if !new.isEmpty { written.set(requirement, (new, mine.first?.block)) }
        }
        let settled = try putTraces(text, written)
        // behind such a fence a block cannot be told from one that is only shown: say what is gone
        if try Markdown.fence(after: head) != nil {
            let every = try Markdown.lines(settled).joined("\n")
            missing += try traceBlocks(Markdown.lines(head).joined("\n"), shown: true)
                .filter { $0.source != source && !every.contains($0.block) }.map(\.source)
        }
        return (settled, written.keys, missing)
    }

    /// Spectra's archive takes its own `<dir>/.vector-search.db*` line out of .gitignore (#789). Puts the file back when
    /// that is all that changed since HEAD; anything else in it is somebody's work.
    private func putBackIgnoreLines() throws -> [Str] {
        let path = Paths.join(top, ".gitignore")
        let head = try Git.run(top, "show", "HEAD:.gitignore", check: false)
        guard let now = try Git.bytes(of: path), head.code == 0, !Files.isLink(path), now != head.output else { return [] }
        let lines = head.output.parts(at: 0x0A)
        let kept = lines.filter { !Self.isVectorLine($0) }
        func short(_ data: [UInt8]) -> [UInt8] { data.withoutEnd { $0 == 0x0A } }
        // only when Spectra's line was there and is the one taken out (PR #853 review)
        if kept.count == lines.count || short(Array(kept.joined(separator: [0x0A]))) != short(now) { return [] }
        try Files.write(path, head.output)
        return [".gitignore"]
    }

    /// `re.search(rb"\.vector-search\.db\*\s*$", line)`
    static func isVectorLine(_ line: some BidirectionalCollection<UInt8>) -> Bool {
        line.withoutEnd().ends(with: ".vector-search.db*")
    }

    /// The paths of this archive that git reports, as the pathspecs to commit, and every other path git reports
    private func paths(_ hit: Str, _ capabilities: [Str]) throws -> (inside: [Str], outside: [Str]) {
        let dirty = try Git.dirtyPaths(top)
        var own: Set<Str> = [
            "\(specs)/changes/\(name)", "\(specs)/changes/archive/\(hit)", "\(specs)/specs/.gitkeep",
        ]
        own.formUnion(capabilities.map { "\(specs)/specs/\($0)" as Str })
        func isInside(_ path: Str, _ place: Str) -> Bool { path == place || path.hasPrefix(place + "/") }
        return (
            own.filter { place in dirty.contains { isInside($0, place) } }.sorted(),
            dirty.filter { path in !own.contains { isInside(path, $0) } }.sorted()
        )
    }
}

extension Delta {
    /// Where the main spec of a capability differs from what the delta said; `head` is its text at HEAD. Text is
    /// compared, not only titles.
    func mismatches(_ capability: Str, main: Str, head: Str) throws -> [Str] {
        let now = try Markdown.sectionsByTitle(main)
        let before = try Markdown.sectionsByTitle(head)
        let have = try Requirements.read(main)
        func isHeld(_ title: Str, _ lines: [Str]) throws -> Bool { try now[title].map { try Self.holds($0, lines) } ?? false }
        var out: [Str] = []
        for (title, lines) in text.entries where try !isHeld(title, lines) {
            out.append("\(capability): the text of the section `## \(title)` of the change is not in the main spec")
        }
        for (title, lines) in before.entries where title != "Requirements" && !text.contains(title) {
            if try isHeld(title, lines) { continue }
            out.append("\(capability): the section `## \(title)` was in the main spec and is gone or has lost text")
        }
        for (old, new) in renames where !have.contains(new) || (have.contains(old) && !added.contains(old)) {
            out.append("\(capability): the requirement `\(old)` was not renamed to `\(new)`")
        }
        let newNames = Dictionary(renames.map { ($0.old, $0.new) }) { $1 }
        for (operation, names) in [("ADDED", added), ("MODIFIED", modified)] {
            for wanted in names {
                let name = have.contains(wanted) ? wanted : newNames[wanted]
                guard let name, let requirement = have[name] else {
                    out.append("\(capability): the requirement `\(wanted)` (\(operation)) is not in the main spec")
                    continue
                }
                let lines = Array(try Markdown.lines(requirement.block).dropFirst())
                if try Self.compared(lines) != Self.compared(blocks[wanted]!) {
                    out.append("\(capability): the requirement `\(name)` (\(operation)) does not have the text of the change")
                }
            }
        }
        for name in removed where have.contains(name) && !added.contains(name) {
            out.append("\(capability): the requirement `\(name)` (REMOVED) is still in the main spec")
        }
        if try Markdown.fence(after: main) != nil {  // a trace block at its end would stand in the fence (#913)
            out.append("\(capability): a code fence in the main spec never closes")
        }
        return out
    }
}

extension Delta {
    /// The requirements of the change that hold more lines of trace blocks that are none than the text they had before the
    /// archive: there the name of a file broke a block, and the names in it would stay without a word. Spectra writes its
    /// lines without `\r`.
    func brokenTraces(_ capability: Str, of name: Str, main: Str, head: Str) throws -> [Str] {
        let now = try Self.unread(main, name)
        let was = try Self.unread(main.contains("\r\n") ? head : head.replacing("\r\n", with: "\n"), name)
        let newNames = Dictionary(renames.map { ($0.old, $0.new) }) { $1 }
        var before = Ordered<Int>()
        for (old, new) in renames { before.set(new, was[old] ?? 0) }
        for (old, count) in try Self.unread(changed.joined("\n"), name).entries {
            if let name = now.contains(old) ? old : newNames[old] { before.set(name, count) }
        }
        return before.entries.filter { now[$0.key] ?? 0 > $0.value }.map {
            "\(capability): the requirement `\($0.key)` holds lines of a trace block that cannot be read as one (the name of a "
                + "file in it can be the reason)"
        }
    }

    /// For each requirement how many of its lines outside trace blocks begin or end one, or say that it is one of the change
    private static func unread(_ text: Str, _ name: Str) throws -> Ordered<Int> {
        var counts = Ordered<Int>()
        let left = try Patterns.trace.replace(in: text) { _ in .empty }
        for (requirement, block) in try Requirements.read(left, whole: true).entries {
            counts.set(requirement, try Markdown.lines(block.block).count { line in
                line == "<!-- @trace" || line == "source: \(name)" || line.hasPrefix("-->")
            })
        }
        return counts
    }
}

/// The files changed by the commits of this work that name an issue
enum IssueFiles {
    /// nil when no commit names it. Only commits that are not on the remote's default branch are read: where issues and
    /// code live in two repositories, an old commit of the code repository can name its own issue n. When some commit
    /// names the issue with its repository (`<owner>/<repo>#<n>`), a bare `#<n>` does not count.
    static func of(_ top: Str, _ issue: Str) throws -> Set<Str>? {
        let path = try Configuration.locate(from: MainTree.of(top) ?? top)?.path
        let configuration = try path.map(Configuration.content) ?? [:]
        let branch = try Remotes.defaultBranch(top)
        let log = try Git.run(
            top,
            ["log", "--no-show-signature", "--encoding=UTF-8", "-z", "--format=%H%n%B", "HEAD"]
                + (branch.map { ["^" + $0] } ?? []) + ["--"])
        let commits = Str(replacing: log.output).split("\0").filter { !$0.isEmpty }.map { $0.partition("\n") }
        func naming(_ pattern: Pattern) throws -> [Str] {
            try commits.filter { try pattern.search($0.2) != nil }.map(\.0)
        }
        var ids: [Str] = []
        if let repository = configuration["github_repo"]?.string, !repository.isEmpty {
            ids = try naming(Pattern("(?i)" + Configuration.qualified(repository, issue)))
        }
        if ids.isEmpty { ids = try naming(Configuration.issuePattern(configuration, issue)) }
        if try !ids.allSatisfy({ try Patterns.commitID.matchAtStart($0) != nil }) {
            throw Fail("git log printed a line that is not a commit id")
        }
        if ids.isEmpty { return nil }
        var files: Set<Str> = []
        for id in ids {
            let result = try Git.run(
                top, "diff-tree", "--root", "--no-commit-id", "--no-renames", "--name-only", "-r", "-z", id)
            files.formUnion(result.output.parts(at: 0).filter { !$0.isEmpty }.map { Str(fileSystem: $0) })
        }
        return files
    }
}

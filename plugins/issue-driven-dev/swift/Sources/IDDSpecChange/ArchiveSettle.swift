import IDDSystem
import IDDText

/// The main spec of a capability after the archive
private struct MainSpec {
    let path: Str
    let text: Str
    let delta: Delta
    /// Did the file end in a line feed at HEAD?
    let endedInLineFeed: Bool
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

/// The step between `spectra archive` and its commit (#557, #617, #664, #678)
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
            let head = try Git.run(top, "show", "HEAD:\(path)", check: false)
            mismatch += try delta.mismatches(
                capability, main: main ?? "", head: head.code == 0 ? Str(replacing: head.output) : "")
            if let main {
                mains.append(MainSpec(
                    path: path, text: main, delta: delta, endedInLineFeed: head.code == 0 && head.output.last == 0x0A))
            }
        }
        if !mismatch.isEmpty { return try emit(["status": "mismatch", "mismatch": .strings(mismatch)], 1) }

        let (removed, untraced) = try rewrite(mains, issue)
        let restored = try putBackIgnoreLines()
        let (inside, outside) = try paths(hits[0], capabilities)
        return try emit(
            [
                "status": "ok", "removed": .strings(removed), "untraced": .strings(untraced.sorted()),
                "restored": .strings(restored), "commit": .strings(inside), "outside": .strings(outside),
            ], 0)
    }

    /// Removes the specs without a requirement and corrects the trace blocks of the others.
    private func rewrite(_ mains: [MainSpec], _ issue: Str) throws -> (removed: [Str], untraced: Set<Str>) {
        let own = try IssueFiles.of(top, issue)
        let tracked = Set(
            try Git.run(top, "ls-files", "-z").output.parts(at: 0).filter { !$0.isEmpty }.map { Str(fileSystem: $0) })
        var removed: [Str] = []
        var untraced: Set<Str> = []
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
            var (text, dropped) = try retrace(main.text, own, tracked)
            // Spectra drops the newline at the end of a file that had one (#789).
            if main.endedInLineFeed, !text.hasSuffix("\n") { text += "\n" }
            if text != main.text {
                try Files.write(path, text.utf8())
                untraced.formUnion(dropped)
            }
        }
        return (removed, untraced)
    }

    /// The text with this change's trace blocks naming only files of the issue, and the paths taken out
    func retrace(_ text: Str, _ own: Set<Str>?, _ tracked: Set<Str>) throws -> (Str, Set<Str>) {
        let titles: Set<Str> = ["code:", "tests:"]
        var dropped: Set<Str> = []
        let new = try Patterns.trace.replace(in: text) { match in
            let lines = match[1].split("\n")
            if !lines.contains("source: \(name)") { return match[0] }
            let paths = lines.filter { $0.hasPrefix("  - ") }.map { $0.from(4) }
            let out = paths.filter { !(own ?? tracked).contains($0) }
            if out.isEmpty { return match[0] }
            dropped.formUnion(out)
            var kept = lines.filter { !($0.hasPrefix("  - ") && out.contains($0.from(4))) }
            if out.count == paths.count {  // nothing is left: name the files the issue did change
                kept = kept.filter { !titles.contains($0) } + ["code:"]
                    + (own ?? []).sorted().filter { !$0.hasPrefix(specs + "/") }.map { "  - \($0)" }
            }
            let last = kept.indices.filter { at in
                !titles.contains(kept[at]) || (at + 1 < kept.count && kept[at + 1].hasPrefix("  - "))
            }
            return "<!-- @trace\n" + last.map { kept[$0] }.joined("\n") + "\n-->"
        }
        return (new, dropped)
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
        return out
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

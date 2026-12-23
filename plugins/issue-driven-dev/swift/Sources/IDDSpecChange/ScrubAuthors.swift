import IDDSystem
import IDDText

/// Takes the address of an author out of change metadata before it is committed (#611).
struct ScrubAuthors {
    let top: Str
    let specs: Str
    var changes: Str { Paths.join(top, specs, "changes") }

    /// git status codes of an unresolved merge
    private static let unmerged: Set<Str> = ["DD", "AU", "UD", "UA", "DU", "AA", "UU"]

    private struct Candidate: Hashable, Comparable {
        let path: Str
        /// Does the index hold a copy that differs from HEAD?
        let isStaged: Bool
        static func < (left: Candidate, right: Candidate) -> Bool {
            left.path == right.path ? !left.isStaged && right.isStaged : left.path < right.path
        }
    }

    private struct Rewrite {
        let candidate: Candidate
        let text: Str
        let permissions: UInt32
    }

    /// The text with the address removed from created_by and archived_by lines, and whether anything changed. Only the
    /// line breaks of YAML count.
    static func scrub(_ text: Str) throws -> (Str, changed: Bool) {
        let mark: Str = text.hasPrefix("\u{FEFF}") ? "\u{FEFF}" : ""
        var changed = false
        let lines = try Patterns.lineEnd.splitKeeping(text.from(mark.count)).map { line, end in
            guard let match = try Patterns.author.matchAtStart(line) else { return line + end }
            changed = true
            return match[1] + ":" + (match[2].isEmpty ? "" : " " + match[2]) + end
        }
        return (mark + lines.joined(""), changed)
    }

    func run() throws -> [Str] {
        do {
            // No changes/ directory: nothing to scan. A symlink (or a file) there is not followed.
            guard try Files.status(changes, followLinks: false).kind == .directory else { return [] }
        } catch let failure as SystemFailure {
            if failure.typeName == "FileNotFoundError" { return [] }
            throw Fail("cannot read \(specs)/changes: \(failure.reason)")
        }
        let candidates = try candidates()
        try walk(changes)  // git status skips a directory it cannot open
        let hasHead = try Git.succeeds(top, "rev-parse", "--verify", "-q", "HEAD^{commit}")
        // Read and check every file before rewriting any, so an error leaves them all as they were.
        let rewrites = try Set(candidates).sorted().compactMap { try rewrite($0, hasHead: hasHead) }
        var cleaned: [Str] = []
        for one in rewrites {
            try apply(one, done: cleaned.isEmpty ? "" : " (already rewritten: \(cleaned.joined(", ")))")
            cleaned.append(one.candidate.path)
        }
        return cleaned
    }

    private func candidates() throws -> [Candidate] {
        let status = try Git.run(
            top, "status", "--porcelain=v1", "-z", "--untracked-files=all", "--", "\(specs)/changes")
        var entries = status.output.parts(at: 0)[...]
        var found: [Candidate] = []
        while let entry = entries.popFirst() {
            if entry.count < 4 { continue }
            let (code, path) = (Str(replacing: entry.prefix(2)), Str(fileSystem: entry.dropFirst(3)))
            if code.contains("R") || code.contains("C") { _ = entries.popFirst() }  // the old path comes next
            if Paths.name(path) != ".openspec.yaml" { continue }
            if Self.unmerged.contains(code) {
                throw Fail("\(path) has a merge conflict; resolve it before scrub-authors runs")
            }
            if code.contains("D") { continue }
            found.append(Candidate(path: path, isStaged: !Str(" ?").contains(code.prefix(1))))
        }
        return found
    }

    /// Opens every directory below changes/, so that one that cannot be read is an error.
    private func walk(_ directory: Str) throws {
        let names: [Str]
        do {
            names = try Files.list(directory)
        } catch let failure as SystemFailure {
            throw Fail(
                "cannot read \(try Paths.relative(directory, to: top)) under \(specs)/changes: \(failure.reason)")
        }
        for path in names.map({ Paths.join(directory, $0) }) where Files.isDirectory(path) && !Files.isLink(path) {
            try walk(path)
        }
    }

    /// Is every directory from changes/ down to this one a real directory, not a symlink? One that is missing is not;
    /// any other error reading one is a `Fail`.
    private func isReached(_ directory: Str) throws -> Bool {
        let relative = try Paths.relative(directory, to: changes)
        if relative == "." { return true }
        if relative == ".." || relative.hasPrefix("../") { return false }  // not "..draft", a real name
        var here = changes
        for part in relative.split("/") {
            here = Paths.join(here, part)
            do {
                if try Files.status(here, followLinks: false).kind != .directory { return false }
            } catch let failure as SystemFailure {
                if failure.typeName == "FileNotFoundError" { return false }
                throw Fail("cannot read \(try Paths.relative(here, to: top)): \(failure.reason)")
            }
        }
        return true
    }

    private func rewrite(_ candidate: Candidate, hasHead: Bool) throws -> Rewrite? {
        let path = candidate.path
        let full = Paths.join(top, path)
        guard try isReached(Paths.directory(full)) else { return nil }  // not read, like a symlinked file
        let status: FileStatus
        let data: [UInt8]
        do {
            status = try Files.status(full, followLinks: false)
            if status.kind != .file { return nil }
            data = try Files.read(full)
        } catch let failure as SystemFailure {
            throw Fail("cannot read \(path): \(failure.reason)")
        }
        if hasHead, try !Git.run(top, "ls-tree", "-z", "HEAD", "--", path).output.isEmpty {
            let head = try Git.run(top, "show", "HEAD:\(path)", check: false)
            if head.code != 0 { throw Fail("cannot read HEAD's copy of \(path): \(Git.shortErrors(head))") }
            if head.output == data { return nil }  // the working copy matches HEAD; the requirement leaves it unchanged
        }
        guard let text = try? Str(utf8: data) else { throw Fail("\(path) is not UTF-8") }
        let (new, changed) = try Self.scrub(text)
        return changed ? Rewrite(candidate: candidate, text: new, permissions: status.permissions) : nil
    }

    private func apply(_ one: Rewrite, done: Str) throws {
        let path = one.candidate.path
        do {
            try Files.replace(
                Paths.join(top, path), with: one.text.utf8(), permissions: one.permissions, prefix: ".openspec.yaml.")
        } catch let failure as SystemFailure {
            throw Fail("cannot write \(path): \(failure.reason)\(done)")
        }
        if !one.candidate.isStaged { return }
        // The next commit takes the staged copy, so stage the rewritten one.
        let added = try Git.run(top, "add", "--", path, check: false)
        if added.code != 0 {
            throw Fail("rewrote \(path) but could not stage it again: \(Git.shortErrors(added))\(done)")
        }
        let staged = try Git.run(top, "show", ":\(path)", check: false)
        if staged.code != 0 {
            throw Fail(
                "rewrote and staged \(path) but could not read the staged copy back: \(Git.shortErrors(staged))\(done)")
        }
        guard let text = try? Str(utf8: staged.output) else {
            throw Fail("rewrote \(path), but its staged copy is not UTF-8 (a clean filter?)\(done)")
        }
        if try Self.scrub(text).changed {
            throw Fail("rewrote \(path), but its staged copy still holds an address (a clean filter?)\(done)")
        }
    }
}

extension SpecChange {
    static func scrubAuthors(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(arguments, allowed: ["--cwd"], required: ["--cwd"])
        do {
            let top = try Git.top(of: options["--cwd"])
            let cleaned = try ScrubAuthors(top: top, specs: SpecDirectory.inWorkingTree(top)).run()
            return try emit(["status": "ok", "cleaned": .strings(cleaned)], 0)
        } catch let fail as Fail {
            return try emit(["status": "error", "reason": .string(fail.message)], 2)
        }
    }
}

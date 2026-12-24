import IDDSystem
import IDDText

/// The spec directory of a repository that has none (#503)
enum Bootstrap {
    static let shared: [Str] = ["CLAUDE.md", ".gitignore"]

    /// Is the spec directory there without HEAD holding any of it: files git reports, not committed? A `Fail` when git
    /// ignores it. A repository without a commit, or an empty directory, is not judged.
    static func isUncommitted(_ top: Str, _ specs: Str) throws -> Bool {
        if try !Git.succeeds(top, "rev-parse", "--verify", "-q", "HEAD^{commit}") { return false }
        if try !Git.run(top, "ls-tree", "HEAD", "--", specs).output.isBlank { return false }
        // check-ignore refuses the literal pathspecs that `Git.run` sets; its argument is a path, not a pattern.
        var environment = Environment.current
        environment["GIT_LITERAL_PATHSPECS"] = nil
        let ignored: Int32
        do {
            ignored = try Command(
                ["git", "-C", top, "check-ignore", "-q", "--no-index", "--", "\(specs)/specs/x/spec.md"],
                environment: environment, limit: Git.limit
            ).run().code
        } catch is TimeoutFailure {
            throw Fail("git check-ignore did not end within \(TimeoutFailure.shown(Git.limit)) seconds")
        }
        if ignored == 0 {
            throw Fail("git ignores \(specs)/, so no spec can be committed: take the rule out of the ignore file")
        }
        return try Git.dirtyPaths(top).contains { $0.hasPrefix(specs + "/") }
    }

    /// Does the working copy of CLAUDE.md or .gitignore differ from HEAD only by the part Spectra writes?
    static func hasOnlySpectrasPart(_ top: Str, _ path: Str) throws -> Bool {
        let old = Str(replacing: try Git.run(top, "show", "HEAD:\(path)", check: false).output).strip()
        let now = Str(replacing: try Git.bytes(of: Paths.join(top, path)) ?? [])
        if !old.isEmpty && !now.contains(old) { return false }
        let rest = (old.isEmpty ? now : now.replacing(old, with: "", most: 1)).strip()
        if path == "CLAUDE.md" {
            return rest.hasPrefix("<!-- SPECTRA:START") && rest.hasSuffix("<!-- SPECTRA:END -->")
                && rest.count(of: "<!-- SPECTRA:") == 2
        }
        let own: Set<Str> = ["", "# Spectra app data", ".spectra/"]
        return !rest.isEmpty && rest.splitLines().allSatisfy { own.contains($0.strip()) }
    }

    static func commit(_ top: Str, _ paths: [Str], _ issue: Str) throws {
        _ = try Git.run(top, ["add", "--"] + paths)
        _ = try Git.run(
            top, ["commit", "-q", "-m", "chore: initialise Spectra, for the spec of this issue (#\(issue))", "--"] + paths)
    }

    /// Is the path one that `spectra init` makes? A change under <spec dir>/changes/ is not.
    static func isMade(_ path: Str, _ specs: Str) -> Bool {
        path == ".spectra.yaml" || path.hasPrefix(".claude/skills/spectra-") || path.hasPrefix(".claude/commands/spectra")
            || path.hasPrefix(specs + "/")
                && (!path.hasPrefix(specs + "/changes/") || path == specs + "/changes/archive/.gitkeep")
    }

    /// Runs `spectra init`, puts the settings of Claude Code back and commits what was made.
    static func make(_ top: Str, _ issue: Str) throws -> (committed: [Str], left: [Str]) {
        let command: Str
        switch try SpectraCommand.choose(platform: SpectraCommand.platform(), applications: SpectraCommand.applications) {
        case .found(let name): command = name
        case .missing(_, let message): throw Fail(message)
        }
        let skills = Paths.join(top, ".claude", "skills")
        let hasSkills = try Files.isDirectory(skills) && Files.list(skills).contains { $0.hasPrefix("spectra-") }
        let settings = Paths.join(top, ".claude", "settings.json")
        let before = try Git.bytes(of: settings)
        let dirty = try Git.dirtyPaths(top)
        let own = try shared.filter(dirty.contains).map { ($0, try Git.bytes(of: Paths.join(top, $0))) }

        let run: Command.Result
        do {
            run = try Interrupts.hold {
                let result = Result {
                    try Command(
                        [try SpectraCommand.path(), "init"] + (hasSkills ? [] : ["--tools", "claude"]), in: top, limit: 300
                    ).run()
                }
                // The settings of Claude Code are not Spectra's to change: a spec directory does not need them.
                if try Git.bytes(of: settings) != before {
                    if let before { try Files.write(settings, before) } else { try Files.remove(settings) }
                }
                return try result.get()
            }
        } catch let failure as TimeoutFailure {
            throw Fail("`\(command) init` could not be run: \(failure.message)")
        }
        if run.code != 0 { throw Fail("`\(command) init` failed (exit \(run.code)): \(Git.shortErrors(run))") }

        let specs = try SpecDirectory.inWorkingTree(top)
        let made = try Git.dirtyPaths(top).subtracting(dirty).filter { shared.contains($0) || isMade($0, specs) }.sorted()
        if !Files.isDirectory(Paths.join(top, specs)) || !made.contains(where: { $0.hasPrefix(specs + "/") }) {
            throw Fail(
                "`\(command) init` ran, but git sees no new file under \(specs)/ (is it ignored?); nothing was committed")
        }
        try commit(top, made, issue)
        return (made, try own.filter { try Git.bytes(of: Paths.join(top, $0.0)) != $0.1 }.map(\.0).sorted())
    }
}

extension SpecChange {
    static func initialise(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(arguments, allowed: ["--cwd", "--issue"], required: ["--cwd", "--issue"])
        guard try options.hasIssueNumber() else { throw Usage(Options.issueRule) }
        func answer(_ committed: [Str], _ left: [Str]) throws -> Int32 {
            try emit(["status": "ok", "committed": .strings(committed), "left": .strings(left)], 0)
        }
        func failed(_ reason: Str) throws -> Int32 { try emit(["status": "error", "reason": .string(reason)], 2) }
        do {
            let top = try Git.top(of: options["--cwd"])
            if try Git.isLinkedWorktree(top) {
                throw Fail("this is a git linked worktree; spectra writes into the main working tree from here")
            }
            let specs = try SpecDirectory.inWorkingTree(top)
            guard Files.isDirectory(Paths.join(top, specs)) else {
                let (committed, left) = try Bootstrap.make(top, options["--issue"])
                return try answer(committed, left)
            }
            if try !Bootstrap.isUncommitted(top, specs) { return try answer([], []) }
            // An earlier init made the files and its commit failed: commit them now. Spectra is not run again.
            let dirty = try Git.dirtyPaths(top)
            let both = Bootstrap.shared.filter(dirty.contains)
            let made = try
                (dirty.filter { Bootstrap.isMade($0, specs) }
                + both.filter { try Bootstrap.hasOnlySpectrasPart(top, $0) }).sorted()
            if !made.contains(where: { $0.hasPrefix(specs + "/") }) {
                throw Fail(
                    "\(specs)/ holds only changes that are not committed, and no file of an initialised spec directory")
            }
            try Bootstrap.commit(top, made, options["--issue"])
            return try answer(made, both.filter { !made.contains($0) }.sorted())
        } catch let fail as Fail {
            return try failed(fail.message)
        } catch let failure as SystemFailure {
            return try failed(failure.message)
        }
    }
}

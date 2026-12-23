import IDDSystem
import IDDText

/// The IDD configuration above a repository
enum Configuration {
    private static let names: [Str] = [".claude/.idd/local.json", ".claude/issue-driven-dev.local.json"]

    /// The first configuration walking up from a directory, and the directory that holds its .claude/.
    ///
    /// Not scripts/find-idd-config.sh: the entry lies in the issue repository's configuration, so this walk crosses
    /// repositories on purpose (#830, config-protocol `spec_archive`). Below / only, the new file before the legacy one at
    /// each level, stop after HOME.
    static func locate(from start: Str) throws -> (path: Str, root: Str)? {
        let home = try Paths.real(Paths.home())
        var directory = try Paths.real(start)
        while directory != Paths.directory(directory) {  // "/" itself is not read
            for name in names {
                let path = Paths.join(directory, name)
                if Files.isFile(path) { return (path, directory) }
            }
            if directory == home { break }
            directory = Paths.directory(directory)
        }
        return nil
    }

    enum Content {
        case object(JSONObject)
        case unreadable(Str)
    }

    /// The configuration as an object, or why it cannot be read as one
    static func read(_ path: Str, shown: Str) throws -> Content {
        let value: JSONValue
        do {
            var data = try Files.read(path)[...]
            if data.starts(with: [0xEF, 0xBB, 0xBF]) { data = data.dropFirst(3) }
            value = try JSONReader.read(Str(utf8: data))
        } catch let error as PythonError {
            return .unreadable("\(shown) is not readable as JSON (\(error.typeName)); spec_archive was not read")
        }
        guard let object = value.object else {
            return .unreadable("\(shown) is not readable as a JSON object; spec_archive was not read")
        }
        return .object(object)
    }

    /// The configuration, or an empty one when it cannot be read
    static func content(_ path: Str) throws -> JSONObject {
        if case .object(let object) = try read(path, shown: "") { return object }
        return [:]
    }

    /// Does the configuration say that its owner keeps no specs (`"spec": "none"`, #626)?
    static func declinesSpecs(_ top: Str) throws -> Bool {
        let tree = try MainTree.of(top) ?? top
        guard let path = try locate(from: tree)?.path, case .object(let object) = try read(path, shown: "") else {
            return false
        }
        let shown = try Paths.relative(path, to: tree)  // messages never hold an absolute path from this machine
        if object.repeated.contains("spec") {
            throw Fail("\(shown) has more than one entry for spec (the field is written twice)")
        }
        guard let value = object["spec"], !value.isNull else { return false }
        if value.string == "none" { return true }
        throw Fail(
            "spec in \(shown) is \(value.written().prefix(60)); the only value is \"none\" (the owner of this repository "
                + "keeps no specs). Remove the field to keep specs")
    }

    /// A pattern for a commit message that names the issue: #n with the guards of references/pr-issue-matching.md on
    /// both sides, or the issue repository's own owner/repo#n (the form a separate code repository uses).
    static func issuePattern(_ configuration: JSONObject, _ issue: Str) throws -> Pattern {
        var parts: [Str] = [#"(?<![A-Za-z0-9_/-])#"# + issue + "(?![0-9])"]
        if let repository = configuration["github_repo"]?.string, try Patterns.repository.fullMatch(repository) != nil {
            parts.append(qualified(repository, issue))
        }
        return try Pattern("(?i)" + parts.map { "(?:\($0))" }.joined("|"))
    }

    /// `<owner>/<repo>#<n>`
    static func qualified(_ repository: Str, _ issue: Str) -> Str {
        "(?<![A-Za-z0-9_./-])" + repository.escapedForPattern + "#" + issue + "(?![0-9])"
    }
}

/// The repository's main working tree
enum MainTree {
    /// nil when git does not record it. For a linked worktree (its git dir is not the common one): the first entry of
    /// `git worktree list --porcelain`; a bare entry means there is none, and the top level is used; an entry that is the
    /// common git directory itself means git does not know where the main working tree is (a git directory made apart with
    /// --separate-git-dir under a name other than .git, or a submodule), and no key is guessed; for one named .git, git
    /// reports the directory holding it, which is then used. Otherwise the top level (a --separate-git-dir repository
    /// asked from its main working tree included).
    static func of(_ top: Str) throws -> Str? {
        let (own, common) = try Git.directories(top)
        if own == common { return try Paths.real(top) }
        let (path, isBare) = try firstWorktree(top)
        if isBare { return try Paths.real(top) }
        let real = try Paths.real(path)
        return real == common ? nil : real
    }

    /// The first entry `git worktree list --porcelain` prints: the main working tree
    private static func firstWorktree(_ top: Str) throws -> (path: Str, isBare: Bool) {
        let result = try Git.run(top, "worktree", "list", "--porcelain", "-z", check: false)
        let fields = result.code == 0
            ? Str(replacing: result.output).split("\0")
            : try Git.text(top, "worktree", "list", "--porcelain").split("\n")  // git older than 2.36 has no -z
        guard let start = fields.firstIndex(where: { !$0.isEmpty }) else {
            throw Fail("git worktree list printed no working tree")
        }
        let entry = fields[start].from(0)
        guard entry.hasPrefix("worktree ") else {
            throw Fail(
                "git worktree list printed an entry that does not start with its path: \(entry.prefix(60).repr)")
        }
        // The first entry ends at its empty field.
        return (entry.from("worktree ".count), fields[start...].prefix { !$0.isEmpty }.contains("bare"))
    }
}

/// The remotes of a repository
enum Remotes {
    /// The ones git can use here: listed by `git remote` and given a url, a pushurl or a vcs (a remote helper), or a legacy
    /// remotes/<name> or branches/<name> file in the git directory. A section with none of them (remote.origin.prune) is
    /// no remote.
    static func names(_ top: Str) throws -> [Str] {
        let directory = Paths.join(top, Git.oneLine(try Git.text(top, "rev-parse", "--git-common-dir")))
        // Legacy files: newer git no longer lists them, fetch may still read them.
        let legacy = (["remotes", "branches"] as [Str]).map { Paths.join(directory, $0) }
        var names = Set(try Git.text(top, "remote").splitLines().filter { !$0.isEmpty })
        for folder in legacy {
            names.formUnion(((try? Files.list(folder)) ?? []).filter { Files.isFile(Paths.join(folder, $0)) })
        }
        return try names.filter { name in
            // The key being set is what counts, whatever its value: a url of " " names a directory git can fetch from.
            try (["url", "pushurl", "vcs"] as [Str]).contains { key in
                try Git.succeeds(top, "config", "--get-all", "remote.\(name).\(key)")
            } || legacy.contains { Files.isFile(Paths.join($0, name)) }
        }.sorted()
    }

    /// The remote's default branch as this clone last saw it, or nil (no remote, or none of the three names)
    static func defaultBranch(_ top: Str) throws -> Str? {
        try (["refs/remotes/origin/HEAD", "refs/remotes/origin/main", "refs/remotes/origin/master"] as [Str]).first {
            try Git.succeeds(top, "rev-parse", "--verify", "--quiet", $0 + "^{commit}")
        }
    }
}

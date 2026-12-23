import IDDSystem
import IDDText

/// Which branch the spec checks read (#547)
enum ArchiveRef {
    case remote(reason: Str, hasRemote: Bool)
    case local(branch: Str, commit: Str, path: Str, shown: Str, key: Str)

    var object: JSONObject {
        switch self {
        case .remote(let reason, let hasRemote):
            ["status": "remote", "reason": .string(reason), "has_remote": .bool(hasRemote)]
        case .local(let branch, let commit, let path, let shown, let key):
            [
                "status": "local", "branch": .string(branch), "ref": .string(commit), "config": .string(path),
                "config_shown": .string(shown), "key": .string(key),
            ]
        }
    }

    /// The path a key of `spec_archive` names, or nil when the key cannot name one
    static func normal(_ key: Str) -> Str? {
        if key != key.strip() { return nil }
        let short = key.stripEnd("/")
        return short.isEmpty ? nil : Paths.normal(short)
    }

    static func read(_ directory: Str) throws -> ArchiveRef {
        let top = try Git.top(of: directory)
        // hasRemote is false when the repository has no remote at all: callers then stop instead of fetching (git would
        // read a local path named like the remote).
        func remote(_ reason: Str) throws -> ArchiveRef {
            .remote(reason: reason, hasRemote: try !Remotes.names(top).isEmpty)
        }
        guard let tree = try MainTree.of(top) else {
            return try remote(
                "this is a linked worktree whose main working tree git does not record (a repository whose git directory "
                    + "was made apart with --separate-git-dir, or a submodule); no spec_archive key is guessed: run from "
                    + "the main working tree")
        }
        guard let (path, root) = try Configuration.locate(from: tree) else {
            return try remote("no IDD configuration found above the repository")
        }
        let shown = try Paths.relative(path, to: tree)  // messages name the file as seen from the repository
        let configuration: JSONObject
        switch try Configuration.read(path, shown: shown) {
        case .unreadable(let why): return try remote(why)
        case .object(let object): configuration = object
        }
        if configuration.repeated.contains("spec_archive") {
            throw Fail("\(shown) has more than one entry for spec_archive (the field is written twice)")
        }
        guard let field = configuration["spec_archive"], !field.isNull else {
            return try remote("\(shown) has no spec_archive field")
        }
        guard let table = field.object else {
            throw Fail("spec_archive in \(shown) must be an object keyed by repository path")
        }
        let relative = try Paths.relative(tree, to: root)
        guard let key = normal(relative) else {  // never fall back to "." (that is another directory's entry)
            return try remote("this repository's path \(relative.repr) cannot be written as a spec_archive key")
        }
        let entries = table.keys.filter { normal($0) == key }
        guard let first = entries.first, let entry = table[first] else {
            return try remote("spec_archive in \(shown) has no entry for \(key)")
        }
        if entries.count > 1 || table.repeated.contains(where: { normal($0) == key }) {
            throw Fail("spec_archive in \(shown) has more than one entry for \(key)")
        }
        let branch = try branch(entry, at: "spec_archive[\(key.repr)] in \(shown)", top)
        let commit = try commit(of: branch, at: "spec_archive[\(key.repr)] in \(shown)", top)
        return .local(branch: branch, commit: commit, path: path, shown: shown, key: key)
    }

    private static func branch(_ entry: JSONValue, at place: Str, _ top: Str) throws -> Str {
        if let repeated = entry.object?.repeated, !repeated.isEmpty {
            throw Fail("\(place) has more than one entry for \(repeated.map(\.repr).joined(", "))")
        }
        guard let entry = entry.object, entry["ref"]?.string == "local" else {
            throw Fail("\(place): only {\"ref\": \"local\", \"branch\": \"<name>\"} is supported")
        }
        guard let branch = entry["branch"]?.string, !branch.isEmpty, !branch.hasPrefix("-"),
            !branch.units.contains(where: { $0 < 32 || $0 == 127 })
        else { throw Fail("\(place) needs a branch name") }
        let checked = try Git.run(top, "check-ref-format", "--branch", branch, check: false)
        if checked.code != 0 || Str(replacing: checked.output).strip() != branch {
            throw Fail("\(place): \(branch.repr) is not a branch name")
        }
        return branch
    }

    private static func commit(of branch: Str, at place: Str, _ top: Str) throws -> Str {
        let remotes = try Remotes.names(top)
        if !remotes.isEmpty {
            throw Fail(
                "\(place) asks for the local branch, but this repository has a remote (\(remotes.joined(", "))); the local "
                    + "branch is accepted only for a repository without any remote")
        }
        let result = try Git.run(top, "rev-parse", "--verify", "--quiet", "refs/heads/\(branch)^{commit}", check: false)
        if result.code != 0 { throw Fail("\(place) names the branch \(branch.repr), which does not exist here") }
        return try Str(utf8: result.output).strip()
    }
}

extension SpecChange {
    static func archiveRef(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(arguments, allowed: ["--cwd"], required: ["--cwd"])
        let found: ArchiveRef
        do {
            found = try ArchiveRef.read(options["--cwd"])
        } catch let fail as Fail {
            return try emit(["status": "error", "reason": .string(fail.message)], 2)
        }
        return try emit(found.object, 0)
    }

    static func linkBase(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(arguments, allowed: ["--cwd", "--issue"], required: ["--cwd", "--issue"])
        do {
            // The configuration first: remote never reads --issue.
            let found = try ArchiveRef.read(options["--cwd"])
            guard case .local(_, _, let path, _, _) = found else { return try emit(found.object, 0) }
            let issue = options["--issue"]
            // `fullmatch`, unlike the other subcommands: a line feed behind the number is refused here.
            if try !options.hasIssueNumber() || issue.hasSuffix("\n") {
                throw Fail("the issue number must be a positive integer written in digits: \(issue.prefix(20).repr)")
            }
            let top = try Git.top(of: options["--cwd"])
            let configuration = try Configuration.content(path)
            let tag = try LinkBase.tag(top, configuration, issue)
            if let commit = try LinkBase.baseline(top, tag) {
                return try emit(
                    ["status": "ok", "base": .string(commit), "from": "baseline-tag", "tag": .string(tag)], 0)
            }
            if let commit = try LinkBase.beforeFirst(top, configuration, issue) {
                return try emit(["status": "ok", "base": .string(commit), "from": "first-commit"], 0)
            }
            throw Fail("no tag \(tag) on the history of HEAD and no commit there names #\(issue); pass the base by hand")
        } catch let fail as Fail {
            return try emit(["status": "error", "reason": .string(fail.message)], 2)
        }
    }
}

/// Where the link check starts in local mode (#547)
enum LinkBase {
    static func tag(_ top: Str, _ configuration: JSONObject, _ issue: Str) throws -> Str {
        if let format = configuration["auto_tag"]?.object?["baseline_format"]?.string, format.contains("{N}") {
            let name = format.replacing("{N}", with: issue)
            if try Git.succeeds(top, "check-ref-format", "refs/tags/\(name)") { return name }
        }
        return "idd-\(issue)-baseline"
    }

    /// The commit of the baseline tag when it is an ancestor of HEAD other than HEAD itself
    static func baseline(_ top: Str, _ tag: Str) throws -> Str? {
        let head = try Git.text(top, "rev-parse", "--verify", "HEAD^{commit}").strip()
        let result = try Git.run(top, "rev-parse", "--verify", "--quiet", "refs/tags/\(tag)^{commit}", check: false)
        if result.code != 0 { return nil }
        let commit = try Str(utf8: result.output).strip()
        return try commit != head && Git.succeeds(top, "merge-base", "--is-ancestor", commit, "HEAD") ? commit : nil
    }

    /// The parent of the oldest commit that names the issue
    static func beforeFirst(_ top: Str, _ configuration: JSONObject, _ issue: Str) throws -> Str? {
        let names = try Configuration.issuePattern(configuration, issue)
        // -z: one NUL between commits (a commit message cannot hold NUL); no signature text; UTF-8 whatever
        // i18n.logOutputEncoding says (UTF-16 would put NULs inside every record); HEAD is a revision.
        let log = try Git.run(
            top, "log", "--no-show-signature", "--encoding=UTF-8", "--reverse", "-z", "--format=%H %P%n%B", "HEAD", "--")
        for record in Str(replacing: log.output).split("\0") {
            let (head, _, body) = record.partition("\n")
            let ids = head.splitAtSpace()
            if ids.isEmpty { continue }
            if try !ids.allSatisfy({ try Patterns.commitID.matchAtStart($0) != nil }) {
                throw Fail("git log printed a line that is not commit ids: \(head.prefix(60).repr)")
            }
            if try names.search(body) == nil { continue }
            // The root commit has no parent: the empty tree is the base that leaves its own files in the range (#563).
            return ids.count > 1 ? ids[1] : try Git.emptyTree(top)
        }
        return nil
    }
}

import IDDSystem
import IDDText

/// The calls of git.
enum Git {
    /// Seconds for one command (#558): a tree with millions of paths must not hold an unattended run.
    static let limit: Double = 600

    /// Runs git in a directory. Without `check` an exit code other than 0 is an answer; with it, it is a `Fail`.
    static func run(_ directory: Str, _ arguments: [Str], check: Bool = true, limit: Double = limit) throws -> Command.Result {
        let words = arguments.prefix(2).joined(" ")
        var environment = Environment.current
        environment["GIT_LITERAL_PATHSPECS"] = "1"  // a spec_dir is a path, never pathspec magic
        let result: Command.Result
        do {
            // core.quotePath=false: paths come back as stored, not quoted (a capability named 中文能力 was skipped)
            result = try Command(
                ["git", "-c", "core.quotePath=false", "-C", directory] + arguments, environment: environment, limit: limit
            ).run()
        } catch let failure as SystemFailure where failure.typeName == "FileNotFoundError" {
            throw Fail("git is not on PATH")
        } catch is TimeoutFailure {
            throw Fail("git \(words) did not end within \(TimeoutFailure.shown(limit)) seconds")
        }
        if check, result.code != 0 { throw Fail("git \(words) failed: \(shortErrors(result))") }
        return result
    }

    static func run(_ directory: Str, _ arguments: Str..., check: Bool = true) throws -> Command.Result {
        try run(directory, arguments, check: check)
    }

    /// Does git answer with exit code 0?
    static func succeeds(_ directory: Str, _ arguments: Str...) throws -> Bool {
        try run(directory, arguments, check: false).code == 0
    }

    static func text(_ directory: Str, _ arguments: Str...) throws -> Str {
        try Str(utf8: run(directory, arguments).output)
    }

    /// The start of what a command wrote to stderr, for a message
    static func shortErrors(_ result: Command.Result) -> Str { Str(replacing: result.errors).strip().prefix(200) }

    /// A path git printed on one line: only the line ending git appends goes (a name may end in a space or a newline).
    static func oneLine(_ text: Str) -> Str { text.hasSuffix("\n") ? text.prefix(text.count - 1) : text }

    static func top(of directory: Str) throws -> Str {
        guard Files.isDirectory(directory) else { throw Fail("\(directory) is not a directory") }
        let result = try run(directory, "rev-parse", "--show-toplevel", check: false)
        guard result.code == 0 else { throw Fail("\(directory) is not inside a git repository") }
        // A name may end in whitespace, or not be valid UTF-8: only git's line ending goes, and no byte is refused.
        return oneLine(Str(fileSystem: result.output))
    }

    static func resolve(_ directory: Str, _ revision: Str) throws -> Str {
        let result = try run(directory, "rev-parse", "--verify", "--quiet", "\(revision)^{commit}", check: false)
        guard result.code == 0 else { throw Fail("revision \(revision.repr) does not exist") }
        return try Str(utf8: result.output).strip()
    }

    /// The id of git's empty tree in this repository (it depends on the object format). Git knows it without storing it.
    static func emptyTree(_ top: Str) throws -> Str { try text(top, "hash-object", "-t", "tree", "/dev/null").strip() }

    /// A commit, or the empty tree: the base of work that starts in the root commit (#563).
    static func resolveBase(_ top: Str, _ revision: Str) throws -> Str {
        revision == (try emptyTree(top)) ? revision : try resolve(top, revision)
    }

    /// The paths git status reports (untracked files one by one; ignored files are not reported).
    static func dirtyPaths(_ top: Str) throws -> Set<Str> {
        let result = try run(top, "status", "--porcelain=v1", "-z", "--no-renames", "--untracked-files=all")
        return Set(result.output.parts(at: 0).filter { $0.count > 3 }.map { Str(fileSystem: $0.dropFirst(3)) })
    }

    /// Is this a git linked worktree? Spectra writes into the main working tree from one.
    static func isLinkedWorktree(_ top: Str) throws -> Bool {
        let (own, common) = try directories(top)
        return own != common
    }

    /// The git directory of this working tree and the one of the repository, with links resolved. Asked with plain
    /// --git-dir and --git-common-dir (relative to the top when not absolute): --path-format needs git 2.31.
    static func directories(_ top: Str) throws -> (own: Str, common: Str) {
        let own = Paths.join(top, oneLine(try text(top, "rev-parse", "--git-dir")))
        let common = Paths.join(top, oneLine(try text(top, "rev-parse", "--git-common-dir")))
        return (try Paths.real(own), try Paths.real(common))
    }

    /// The content of a file, or nil when it is not there
    static func bytes(of path: Str) throws -> [UInt8]? {
        do {
            return try Files.read(path)
        } catch let failure as SystemFailure where failure.typeName == "FileNotFoundError" {
            return nil
        }
    }
}

import IDDSystem
import IDDText

/// What a run learns about the submodules of a repository, and the conditions under which one is searched. The
/// docstring of `scripts/spec-change.py` lists them under `links`.
final class Submodules {
    /// A submodule that a tree records
    final class Link {
        enum State: Equatable {
            case searchable
            /// In the spec directory under another name: not searched, and not one that could not be.
            case inSpecs
            case unavailable(Str)
        }

        let path: Str
        let commit: Str
        /// nil until the search reaches it
        var state: State?

        init(path: Str, commit: Str) { (self.path, self.commit) = (path, commit) }
    }

    /// What is known about a directory at a revision
    final class Known {
        var lacksObjects: Bool?
        /// nil: not listed yet; a nil inside: it cannot be listed
        var links: [Link]??
    }

    private let top: Str
    private let specs: Str
    private var places: [[Str]: Known] = [:]
    private var mainDirectories: [Str]?
    private var isGitNewEnough: Bool?

    init(top: Str, specs: Str) { (self.top, self.specs) = (top, specs) }

    func known(_ key: [Str]) -> Known {
        if let known = places[key] { return known }
        let known = Known()
        places[key] = known
        return known
    }

    // MARK: git in a submodule

    /// Reads a checkout without inheriting another repository or fetching missing objects. A checkout that disappears,
    /// becomes unreadable or keeps git busy past the limit is unavailable: exit code 128.
    static func git(
        _ directory: Str, _ arguments: [Str], input: [UInt8]? = nil, limit: Double = Git.limit
    ) throws -> Command.Result {
        var environment = Environment.current
        environment["GIT_LITERAL_PATHSPECS"] = "1"
        environment["GIT_NO_LAZY_FETCH"] = "1"
        for name in [
            "GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES",
            "GIT_COMMON_DIR",
        ] as [Str] {
            environment[name] = nil
        }
        let command = Command(
            ["git", "-c", "core.quotePath=false", "-c", "safe.bareRepository=explicit", "-C", directory] + arguments,
            environment: environment, input: input, limit: limit)
        do {
            return try command.run()
        } catch is SystemFailure {
            return Command.Result(code: 128)
        } catch is TimeoutFailure {
            return Command.Result(code: 128)
        }
    }

    /// Does the object store of a submodule lack, or fail to open, an object of the recorded commit?
    func lacksObjects(_ directory: Str, _ revision: Str) throws -> Bool {
        let list = try Self.git(directory, ["rev-list", "--objects", "--no-walk", "--missing=print", revision])
        if list.code != 0 { return true }
        // git ends every record with a line feed and prints a file name only up to its first line feed (the rest of the
        // name is not printed), so split at line feeds only: a name can hold a carriage return, and "?" starts a record
        // only when an object id follows it.
        var ids: [[UInt8]] = []
        for record in list.output.parts(at: 0x0A) where !record.isEmpty {
            if Self.isMissingObject(record) { return true }
            ids.append(Array(record.prefix { $0 != 0x20 }))
        }
        // rev-list asks only whether each object exists. An object file that is present but cannot be opened (an empty
        // file, for one) is listed as present; git 2.55 and older then skip the file in the search without failing (2.56
        // ends the search with 128): --batch-check opens every object. One that opens and cannot be read to its end is
        // caught by the exit code of the search only when the search reads it: git grep reads the files of a tree, not
        // the target of a symbolic link, so a link whose object cannot be read to its end is not caught there. It gets
        // the ids alone (with the names, every named object would be answered as missing), and it runs with lazy
        // fetching off like every other command here.
        let check = try Self.git(directory, ["cat-file", "--batch-check"], input: ids.flatMap { $0 + [0x0A] })
        let answers = check.output.parts(at: 0x0A).filter { !$0.isEmpty }
        return check.code != 0 || answers.count != ids.count || answers.contains { $0.ends(with: " missing") }
    }

    /// `re.fullmatch(rb"\?[0-9a-f]+", record)`
    static func isMissingObject(_ record: some Collection<UInt8>) -> Bool {
        record.first == 0x3F && record.count > 1
            && record.dropFirst().allSatisfy { 0x30...0x39 ~= $0 || 0x61...0x66 ~= $0 }
    }

    /// Is git 2.45 or later? Older git ignores GIT_NO_LAZY_FETCH, so no submodule is opened with it.
    private func gitIsNewEnough() -> Bool {
        if let isGitNewEnough { return isGitNewEnough }
        let result = try? Command(["git", "version"], limit: Git.limit).run()
        let isNew = result.map { $0.code == 0 && Self.isNewEnough($0.output) } ?? false
        isGitNewEnough = isNew
        return isNew
    }

    /// `re.match(rb"git version (\d+)\.(\d+)", output)` names 2.45 or later.
    static func isNewEnough(_ output: [UInt8]) -> Bool {
        let start = Array("git version ".utf8)
        guard output.starts(with: start) else { return false }
        func isDigit(_ byte: UInt8) -> Bool { 0x30...0x39 ~= byte }
        let rest = output.dropFirst(start.count)
        let major = rest.prefix(while: isDigit)
        guard !major.isEmpty, rest.dropFirst(major.count).first == 0x2E else { return false }
        let minor = rest.dropFirst(major.count + 1).prefix(while: isDigit)
        guard !minor.isEmpty else { return false }
        return Version.isAtLeast([Str(replacing: major), Str(replacing: minor)], [2, 45])
    }

    // MARK: may it be searched?

    func state(_ link: Link, _ directory: Str) throws -> Link.State {
        let bad: Set<Str> = ["", ".", ".."]
        if Paths.isAbsolute(link.path) || link.path.split("/").contains(where: bad.contains) {
            return .unavailable("path leaves the repository")
        }
        // Condition 2: not under the top directory, or one of the two directories of git, or under one.
        if try leavesRepository(directory) { return .unavailable("path leaves the repository") }
        if try isInSpecDirectory(directory) { return .inSpecs }
        if !Files.isDirectory(directory) || Files.isLink(directory) || !Files.isThere(Paths.join(directory, ".git")) {
            return .unavailable("not checked out")
        }
        if !gitIsNewEnough() { return .unavailable("git is older than 2.45") }
        let result = try Self.git(directory, ["rev-parse", "--show-toplevel"])
        if result.code != 0 { return .unavailable("git refused to open it") }
        // Condition 5: git names another directory as the top (compared as directories).
        guard let named = try? Files.status(Git.oneLine(Str(fileSystem: result.output))),
            let own = try? Files.status(directory), named.isSameFile(as: own)
        else { return .unavailable("not checked out") }
        if try Self.git(directory, ["cat-file", "-e", link.commit + "^{commit}"]).code != 0 {
            return .unavailable("recorded commit \(link.commit.prefix(12)) is not in its object store")
        }
        return .searchable
    }

    /// The two directories git names at the top directory: the git directory of this working tree and the common git
    /// directory of the repository (in a linked worktree they differ). Asked once in a run, and only when a submodule's
    /// directory is examined. A relative answer is relative to the top directory, where git ran; an answer that names no
    /// directory ends the run (joined to the top directory it would be the top directory, which is never compared).
    private func gitDirectories() throws -> [Str] {
        if let mainDirectories { return mainDirectories }
        let found = try ["--absolute-git-dir", "--git-common-dir"].map { (option: Str) in
            let printed = Git.oneLine(Str(fileSystem: try Git.run(top, "rev-parse", option).output))
            if printed.isEmpty { throw Fail("the git directory of the repository cannot be read") }
            return Paths.join(top, printed)
        }
        mainDirectories = found
        return found
    }

    /// The directories passed on the way from directory, with symbolic links resolved, up to the top directory: the
    /// resolved directory itself, unless it is the top directory, and each directory between the two. nil when the top
    /// directory is not met on the way up to the root.
    ///
    /// Directories are compared, not names: two paths name one directory when the operating system reports the same
    /// device and inode for both. A resolved path can spell the top directory otherwise than git does (another letter
    /// case on a volume that folds case; on macOS, with /System/Volumes/Data in front). A directory that cannot be
    /// examined (one that is not there, for one) is not the top directory.
    private func directoriesBelowTop(_ directory: Str) throws -> [Str]? {
        guard let topStatus = try? Files.status(top) else {
            throw Fail("the top directory of the repository cannot be read")
        }
        var passed: [Str] = []
        var current = try Paths.real(directory)
        while true {
            if let here = try? Files.status(current), here.isSameFile(as: topStatus) { return passed }
            let parent = Paths.directory(current)
            if parent == current { return nil }  // the root, and the top directory was not met
            passed.append(current)
            current = parent
        }
    }

    /// Condition 2 fails: the top directory is not met on the way up from the directory, or a directory passed on that
    /// way is one of the two that git names at the top directory. Git is asked for the two only when the top directory
    /// was met. A git directory made apart can have any name.
    private func leavesRepository(_ directory: Str) throws -> Bool {
        guard let passed = try directoriesBelowTop(directory) else { return true }
        let wanted = try gitDirectories().map { path in
            guard let status = try? Files.status(path) else {
                throw Fail("the git directory of the repository cannot be read")
            }
            return status
        }
        return Self.isOne(of: passed, in: wanted)
    }

    /// Is the directory, with symbolic links resolved, the spec directory of the main repository or under it? Asked after
    /// condition 2 holds, so the top directory is met on the way up. A link, or another spelling of the name, can lead
    /// into the spec directory from a path that is not under it by name. A spec directory that cannot be examined (one
    /// that is not there) has nothing under it.
    private func isInSpecDirectory(_ directory: Str) throws -> Bool {
        guard let passed = try directoriesBelowTop(directory), !passed.isEmpty,
            let specs = try? Files.status(Paths.join(top, specs))
        else { return false }
        return Self.isOne(of: passed, in: [specs])
    }

    private static func isOne(of paths: [Str], in wanted: [FileStatus]) -> Bool {
        paths.contains { path in
            guard let here = try? Files.status(path) else { return false }
            return wanted.contains { $0.isSameFile(as: here) }
        }
    }
}

/// Version numbers, which have no largest one
enum Version {
    /// Are the numbers, compared one after another, `least` or more?
    static func isAtLeast(_ numbers: [Str], _ least: [Int]) -> Bool {
        for (number, wanted) in zip(numbers.map { $0.decimalNumber() }, least.map { Str($0) }) where number != wanted {
            return !Str.isLessNumber(number, wanted)
        }
        return true
    }
}

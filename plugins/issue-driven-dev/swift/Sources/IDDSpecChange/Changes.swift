import IDDSystem
import IDDText

/// Spectra's lists of changes
enum Changes {
    /// The names in the active or the parked list, as run in a directory; a `Fail` on anything else.
    static func list(_ directory: Str, parked: Bool) throws -> [Str] {
        let path = try SpectraCommand.path()
        let arguments: [Str] = parked ? ["list", "--parked", "--json"] : ["list", "--json"]
        let key: Str = parked ? "parked" : "changes"
        let shown = "`spectra \(arguments.joined(" "))`" as Str
        let result = try run([path] + arguments, in: directory, shown: shown)
        if result.code != 0 { throw Fail("\(shown) failed (exit \(result.code))") }
        let value: JSONValue
        do {
            value = try JSONReader.read(Str(utf8: result.output))
        } catch let error as PythonError where !(error is JSONDepthFailure) {
            throw Fail("\(shown) did not print JSON")
        }
        let names = value.object?[key]?.array?.map { $0.object?["name"]?.string }
        guard let names, names.allSatisfy({ $0 != nil }) else {
            throw Fail("\(shown) printed JSON without a `\(key)` array of named changes")
        }
        return names.map { $0! }
    }

    /// Runs Spectra; a `Fail` when it cannot be started or does not end.
    static func run(_ command: [Str], in directory: Str, shown: Str) throws -> Command.Result {
        do {
            return try Command(command, in: directory, limit: 120).run()
        } catch let error as PythonError where error is SystemFailure || error is TimeoutFailure {
            throw Fail("\(shown) could not be run: \(error.message)")
        }
    }
}

extension SpecChange {
    static func openChange(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(arguments, allowed: ["--cwd", "--issue"], required: ["--cwd", "--issue"])
        let (directory, issue) = (options["--cwd"], options["--issue"])
        func failed(_ reason: Str) throws -> Int32 {
            try emit(["status": "error", "change": "", "reason": .string(reason)], 2)
        }
        let active: [Str]
        let parked: [Str]
        do {
            guard try options.hasIssueNumber() else { throw Fail(Options.issueRule) }
            guard Files.isDirectory(directory) else { throw Fail("\(directory) is not a directory") }
            active = try Changes.list(directory, parked: false)
            parked = try Changes.list(directory, parked: true)
        } catch let fail as Fail {
            return try failed(fail.message)
        }
        let start = "idd-\(issue)-" as Str
        let found = active.filter { $0.hasPrefix(start) }.map { ($0, false) }
            + parked.filter { $0.hasPrefix(start) }.map { ($0, true) }
        if found.count > 1 {  // #496: which one the run goes on with is not guessed
            return try failed(
                "issue \(issue) has \(found.count) open changes ("
                    + found.map { $0 + ($1 ? " parked" : "") }.joined(", ") + "): archive or remove all but one")
        }
        if let (name, isParked) = found.first {
            return try emit(["status": "open", "change": .string(name), "parked": .bool(isParked)], 0)
        }
        return try emit(["status": "none", "change": ""], 0)
    }

    static func tasks(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(arguments, allowed: ["--cwd", "--change"], required: ["--cwd", "--change"])
        let name = try options.changeName("--change")
        do {
            let top = try Git.top(of: options["--cwd"])
            let isParked = try Changes.list(top, parked: true).contains(name)
            if isParked {
                let shown = "`spectra unpark \(name)`" as Str
                let result = try Changes.run([try SpectraCommand.path(), "unpark", name], in: top, shown: shown)
                if result.code != 0 { throw Fail("\(shown) failed (exit \(result.code)); the change is still parked") }
            }
            let path = Paths.join(top, try SpecDirectory.inWorkingTree(top), "changes", name, "tasks.md")
            if Files.isLink(path) || !Files.isFile(path) {
                throw Fail("the change \(name) has no tasks.md in the working tree (it is neither there nor parked)")
            }
            let text: Str
            do {
                text = try Files.readTextReplacing(path)
            } catch let failure as SystemFailure {
                throw Fail("cannot read tasks.md of \(name): \(failure.reason)")
            }
            let tasks = try text.splitLines().compactMap { try Patterns.task.matchAtStart($0)?[1] }
            if tasks.isEmpty { throw Fail("tasks.md of \(name) holds no task (no `- [ ]` item)") }
            return try emit(["status": "ok", "unparked": .bool(isParked), "tasks": .strings(tasks)], 0)
        } catch let fail as Fail {
            return try emit(["status": "stop", "reason": .string(fail.message)], 1)
        }
    }
}

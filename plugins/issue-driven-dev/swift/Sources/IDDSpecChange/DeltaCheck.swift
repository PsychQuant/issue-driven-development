import IDDSystem
import IDDText

extension Delta {
    /// What the link check would report about the Examples of a delta whatever tests there are (#657). It runs after the
    /// archive, when a correction costs a change of its own.
    func exampleFaults(main: Str?) throws -> [Str] {
        // A requirement of the main spec keeps its Examples unless the delta replaces or removes its text. A rename alone
        // keeps the text under the new name, so its Examples still count (PR #853 review).
        let replaced = Set(plain.keys).union(removed)
        let gone = replaced.union(renames.filter { replaced.contains($0.old) || replaced.contains($0.new) }.map(\.old))
        var titles = try Requirements.read(main ?? "").entries.filter { !gone.contains($0.key) }
            .flatMap { try Requirements.examples($0.value.plain) }
        titles += try plain.entries.flatMap { try Requirements.examples($0.value) }
        var faults: [Str] = []
        for (name, lines) in plain.entries {
            let examples = try Requirements.examples(lines)
            var under: Str = .empty
            for line in lines {  // the line under the requirement itself may say what part no test covers; that is no fault
                if try Patterns.heading.matchAtStart(line) != nil {
                    under = try Patterns.example.matchAtStart(line)?[1].strip() ?? .empty
                } else if !under.isEmpty, try Patterns.noCheck.matchAtStart(line) != nil {
                    faults.append(
                        "the Example `\(under)` of the requirement `\(name)` has a `No executable check:` line, which does "
                            + "not exempt an Example: give it a marked test, or write the requirement without any "
                            + "`##### Example:` and with the line. A line about a part that no test covers goes above the "
                            + "first `#### Scenario:`")
                }
            }
            if examples.contains("") { faults.append("an Example of the requirement `\(name)` has no title") }
            var seen: Set<Str> = [""]
            for title in examples where seen.insert(title).inserted && titles.count(where: { $0 == title }) > 1 {
                faults.append(
                    "the Example title `\(title)` of the requirement `\(name)` is used more than once in this capability: "
                        + "give each its own")
            }
        }
        return faults
    }

    /// What the archive would drop from this delta, or not apply, without an error
    func archiveFaults(main: Ordered<[Str]>?) throws -> [Str] {
        let put: Str = "put its text under the requirement it belongs to"
        var faults = dropped.map { title in
            "the archive drops the section `## \(title)` without saying so: "
                + (main == nil
                    ? "put its text under `## Purpose` as `### \(title)`, or under the requirement it belongs to" : put)
        }
        if let main, let purpose = text["Purpose"], try !Self.holds(main["Purpose"] ?? [], purpose) {
            faults.append(
                "the archive keeps the Purpose that the main spec has and drops this one without saying so: \(put), and "
                    + "leave `## Purpose` out of the delta")
        }
        return faults
            + badRenames.map { old, new in
                "the archive does not apply this rename: write it as two lines, without backticks: `- FROM: ### "
                    + "Requirement: \(old)` and below it, indented by two spaces, `TO: ### Requirement: \(new)`"
            }
    }
}

extension SpecChange {
    static func deltaCheck(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(arguments, allowed: ["--cwd", "--change"], required: ["--cwd", "--change"])
        let name = try options.changeName("--change")
        func failed(_ reason: Str) throws -> Int32 {
            try emit(["status": "error", "fix": [], "reason": .string(reason)], 2)
        }
        var fix: [JSONValue] = []
        func report(_ file: Str, _ what: Str) { fix.append(.object(["file": .string(file), "what": .string(what)])) }
        do {
            let top = try Git.top(of: options["--cwd"])
            let specs = try SpecDirectory.inWorkingTree(top)
            let change = Paths.join(top, specs, "changes", name)
            guard Files.isDirectory(change) else {
                throw Fail("the change \(name) is not in the working tree (unpark it first)")
            }
            var hint: Str = .empty
            for (capability, path, delta) in try Delta.all(in: change) {
                let main = try Git.bytes(of: Paths.join(top, specs, "specs", capability, "spec.md")).map { try Str(utf8: $0) }
                if !delta.renames.isEmpty {
                    hint = " (a requirement that the same delta renames: Spectra 3.0.0 wants its old name under MODIFIED, "
                        + "3.1.0 the new one)"
                }
                let shown = try Paths.relative(path, to: top)
                try delta.exampleFaults(main: main).forEach { report(shown, $0) }
                try delta.archiveFaults(main: main.map(Markdown.sectionsByTitle)).forEach { report(shown, $0) }
            }
            let command = [try SpectraCommand.path(), "validate", name]
            let result: Command.Result
            do {
                result = try Command(command, in: top, limit: 120).run()
            } catch let failure as TimeoutFailure {
                throw Fail("`spectra validate \(name)` could not be run: \(failure.message)")
            }
            let said = Str(replacing: result.output + result.errors).splitLines().map { $0.strip() }
                .filter { !$0.isEmpty }.map { $0.replacing(top + "/", with: "") }
            for line in said where try Patterns.notApplied.search(line) != nil { report("", line + hint) }
            if result.code != 0 { report("", "`spectra validate` fails: " + said.joined(" ").prefix(400)) }
            return try emit(["status": fix.isEmpty ? "ok" : "fix", "fix": .array(fix)], fix.isEmpty ? 0 : 1)
        } catch let fail as Fail {
            return try failed(fail.message)
        } catch let error as PythonError where error is SystemFailure || error is DecodeFailure {
            return try failed(error.message)
        }
    }
}

import IDDSystem
import IDDText

extension SpecChange {
    static func links(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(arguments, allowed: ["--base", "--head", "--cwd", "--file"], required: ["--base"])
        do {
            let form = try options.optional("--file").map { try Declaration.read(file: $0).form } ?? ""
            let top = try Git.top(of: options.optional("--cwd") ?? ".")
            let base = try Git.resolveBase(top, options["--base"])
            let head = try Git.resolve(top, options.optional("--head") ?? "HEAD")
            let range = SpecRange(
                top: top, base: base, head: head, specs: try SpecDirectory.at(head, top),
                baseSpecs: try SpecDirectory.at(base, top))
            let files: SpecRange.SpecFiles?
            do {
                files = try range.specFiles(form: form)
            } catch is DecodeFailure {
                throw Fail("a path under the spec directory is not valid UTF-8")
            }
            guard let files else {
                return try answer("ok", "form \(form): the repository holds no spec, so there is nothing to link", 0)
            }
            let missing = try range.missing(files)
            if !missing.isEmpty { return try answer("missing", "\(missing.count) item(s) without a check", 1, missing: missing) }
            return try answer("ok", "", 0)
        } catch let fail as Fail {
            return try answer("error", Str(replacing: fail.message.fileSystemBytes()), 2)
        } catch let error as PythonError {
            return try answer("error", Str(replacing: error.message.fileSystemBytes()), 2)
        }

        func answer(_ status: Str, _ reason: Str, _ code: Int32, missing: [JSONValue] = []) throws -> Int32 {
            try emit(["status": .string(status), "missing": .array(missing), "reason": .string(reason)], code)
        }
    }
}

/// The specs at both ends of a range of commits
struct SpecRange {
    let top: Str
    let base: Str
    let head: Str
    /// The spec directory at the head, and at the base
    let specs: Str
    let baseSpecs: Str

    struct SpecFiles {
        let head: [Str]
        /// The path at the base, by the part behind the spec directory
        let base: [Str: Str]
    }

    /// The spec files; nil when there is no spec and the form declares that there is no change (#660).
    func specFiles(form: Str) throws -> SpecFiles? {
        var baseFiles: [Str: Str] = [:]
        for path in try specFiles(base, baseSpecs) { baseFiles[path.from(baseSpecs.count)] = path }
        if try !holdsFiles(head, specs) {
            if Declaration.withoutChange.contains(form), try !holdsFiles(base, baseSpecs) { return nil }
            throw Fail("\(specs)/specs/ holds no tracked file at \(head.prefix(12)): check `spec_dir` in .spectra.yaml")
        }
        let headFiles = try specFiles(head, specs)
        // #493: a range that points spec_dir elsewhere and leaves the specs where they were would have its changes to
        // them unread. A real move leaves none behind; a first spec directory had none before.
        if specs != baseSpecs, !baseFiles.isEmpty, try holdsFiles(head, baseSpecs) {
            throw Fail(
                "spec_dir in .spectra.yaml changes in this range from \(baseSpecs) to \(specs), and \(baseSpecs)/specs/ "
                    + "still holds specs at the head: move them all or leave spec_dir as it was")
        }
        return SpecFiles(head: headFiles, base: baseFiles)
    }

    private func listing(_ revision: Str, _ directory: Str) throws -> Str {
        try Git.text(top, "ls-tree", "-r", "-z", "--name-only", revision, "--", "\(directory)/specs/")
    }

    private func holdsFiles(_ revision: Str, _ directory: Str) throws -> Bool {
        try !listing(revision, directory).strip("\0").isEmpty
    }

    private func specFiles(_ revision: Str, _ directory: Str) throws -> [Str] {
        let start = "\(directory)/specs/" as Str
        return try listing(revision, directory).split("\0").filter { path in
            try path.hasPrefix(start) && Patterns.specFile.matchAtStart(path.from(start.count)) != nil
        }
    }

    private func read(_ revision: Str, _ path: Str) throws -> Str {
        let output = try Git.run(top, "show", "\(revision):\(path)").output
        do {
            return try Str(utf8: output)
        } catch {
            throw Fail("\(path) at \(revision.prefix(12)) is not UTF-8 text")
        }
    }

    // MARK: what has no check

    func missing(_ files: SpecFiles) throws -> [JSONValue] {
        var search = MarkerSearch(top: top, head: head, specs: specs)
        var missing: [JSONValue] = []
        for path in files.head {
            let capability = path.from(specs.count + "/specs/".count).split("/")[0]
            func report(_ requirement: Str, _ example: Str, _ why: Str) {
                missing.append(.object([
                    "capability": .string(capability), "requirement": .string(requirement), "example": .string(example),
                    "why": .string(why),
                ]))
            }
            let new = try Requirements.read(read(head, path), strict: true)
            let old = try files.base[path.from(specs.count)].map { try Requirements.read(read(base, $0)) } ?? Ordered()
            let titles = try new.entries.flatMap { try Requirements.examples($0.value.plain) }
            for (name, requirement) in new.entries {
                if let before = old[name], try saysTheSame(before, requirement) { continue }
                try check(name, requirement, of: capability, titles, &search, report)
            }
            // #760: an Example that the range took out of the capability while a test still carries its marker: a delta
            // cut short loses one that way, and everything else stays green.
            for (name, requirement) in old.entries {
                let scenarios = try Requirements.scenarioOfExamples(requirement.plain)
                for title in try Requirements.examples(requirement.plain) where !title.isEmpty && !titles.contains(title) {
                    let markers = Marker.ofExample(capability, scenarios[title]!, title)
                    if let file = try search.search(markers).file {
                        report(
                            name, title,
                            "the Example is no longer in the spec, but \(file) still carries its marker: put the Example "
                                + "back, or take the test or its marker away")
                    }
                }
            }
        }
        return missing
    }

    /// Trace comments, blank lines and separators are no part of what a requirement says (#912).
    private func saysTheSame(_ old: Requirement, _ new: Requirement) throws -> Bool {
        try Delta.compared(Markdown.lines(old.block)) == Delta.compared(Markdown.lines(new.block))
    }

    private func check(
        _ name: Str, _ requirement: Requirement, of capability: Str, _ titles: [Str], _ search: inout MarkerSearch,
        _ report: (Str, Str, Str) -> Void
    ) throws {
        let plain = requirement.plain
        let examples = try Requirements.examples(plain)
        if examples.isEmpty {
            let reasons = try plain.compactMap { try Patterns.noCheck.matchAtStart($0)?[1].strip() }
            if reasons.contains(where: { !$0.isEmpty }) { return }
            let scenarios = try Requirements.scenarios(plain)
            if !scenarios.isEmpty,
                try search.finds(
                    Marker.ofScenarios(capability, scenarios), for: "the requirement '\(capability) / \(name)'")
            { return }
            report(
                name, "",
                "no Example, no `No executable check:` line with a reason, and no test marked `spectra-scenario:` for one "
                    + "of its Scenarios")
            return
        }
        let scenarios = try Requirements.scenarioOfExamples(plain)
        for title in examples {
            if title.isEmpty {
                report(name, "", "an Example has no title")
            } else if titles.count(where: { $0 == title }) > 1 {
                report(name, title, "the Example title is used more than once in this capability")
            } else if try !search.finds(
                Marker.ofExample(capability, scenarios[title]!, title), for: "the Example '\(capability) / \(title)'")
            {
                report(name, title, "no tracked file outside \(specs)/ (and not .md) carries its marker")
            }
        }
    }
}

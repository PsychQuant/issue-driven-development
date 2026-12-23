import IDDSystem
import IDDText

/// The `**Spec**:` line of an Implementation Complete comment
struct Declaration {
    let form: Str
    var changes: [Str] = []
    var reason: Str = .empty

    static let declined: Str = "declined by the repository owner"  // #626: what the two declaration lines say
    static let marker: Str = "<!-- idd:comment type=implementation-complete -->"

    /// The forms with nothing to link or archive
    static let withoutChange: Set<Str> = ["no-behaviour-change", "third-party-clone", "declined", "legacy"]

    static func read(_ text: Str) throws -> Declaration {
        func invalid(_ reason: Str) -> Declaration { Declaration(form: "invalid", reason: reason) }
        var hasMarker = false
        var specs: [Str] = []
        for (line, isFenced) in try Markdown.marked(text).lines where !isFenced {
            if line.contains(marker) { hasMarker = true }
            if let match = try Patterns.specLine.matchAtStart(line) { specs.append(match[1].strip()) }
        }
        guard let value = specs.first else {
            return hasMarker
                ? invalid("the comment carries the marker but no **Spec**: line outside a code block")
                : Declaration(form: "legacy", reason: "no marker and no **Spec**: line: posted before this check existed")
        }
        if specs.count > 1 { return invalid("\(specs.count) **Spec**: lines; there must be exactly one") }
        switch value {
        case "no behaviour change": return Declaration(form: "no-behaviour-change")
        case "third-party clone": return Declaration(form: "third-party-clone")
        case declined: return Declaration(form: "declined")
        default: break
        }
        guard value == "change" || value.hasPrefix("change ") else {
            return invalid(
                "unknown form \(value.prefix(60).repr); expected `change <name>`, `no behaviour change`, "
                    + "`third-party clone` or `\(declined)`")
        }
        let names = value.from("change".count).split(",").map { $0.strip() }
        if names.contains(where: \.isEmpty) {
            return invalid("`change` needs one or more change names separated by commas")
        }
        if let bad = try names.first(where: { try Patterns.name.matchAtStart($0) == nil }) {
            return invalid("not a change name (lower-case letters, digits, hyphens): \(bad.prefix(60).repr)")
        }
        if Set(names).count != names.count { return invalid("a change name is listed twice") }
        return Declaration(form: "change", changes: names)
    }

    /// The declaration in a file
    static func read(file path: Str) throws -> Declaration {
        let text: Str
        do {
            text = try Files.readText(path)
        } catch let error as PythonError {
            throw Fail("cannot read \(path): \(error.typeName)")
        }
        return try read(text)
    }
}

extension SpecChange {
    static func declared(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(arguments, allowed: ["--file"], required: ["--file"])
        let found: Declaration
        do {
            found = try Declaration.read(file: options["--file"])
        } catch let fail as Fail {
            Program.printError("spec-change: \(fail.message)")
            return 2
        }
        return try emit(
            ["form": .string(found.form), "changes": .strings(found.changes), "reason": .string(found.reason)],
            found.form == "invalid" ? 1 : 0)
    }

    static func archived(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(
            arguments, allowed: ["--file", "--cwd", "--ref"], required: ["--file", "--cwd", "--ref"])
        func answer(_ status: Str, _ reason: Str, _ code: Int32, missing: [Str] = []) throws -> Int32 {
            try emit(["status": .string(status), "not_archived": .strings(missing), "reason": .string(reason)], code)
        }
        do {
            let found = try Declaration.read(file: options["--file"])
            if found.form == "invalid" { return try answer("refuse", "the **Spec**: line is invalid: " + found.reason, 1) }
            if found.form != "change" { return try answer("pass", "form \(found.form): nothing to archive", 0) }
            let top = try Git.top(of: options["--cwd"])
            let revision = try Git.resolve(top, options["--ref"])
            let specs = try SpecDirectory.at(revision, top)
            let listing: Str
            do {
                listing = try Git.text(
                    top, "ls-tree", "-d", "-z", "--name-only", revision, "--", "\(specs)/changes/", "\(specs)/changes/archive/")
            } catch is DecodeFailure {  // exit 1 would read as refuse (#558)
                throw Fail("a path under \(specs)/changes/ is not valid UTF-8")
            }
            let directories = Set(listing.split("\0").filter { !$0.isEmpty })
            let archive = directories.filter { $0.hasPrefix("\(specs)/changes/archive/") }.map(Paths.name)
            var missing: [Str] = []
            var why: [Str] = []
            for name in found.changes {
                let isOpen = directories.contains("\(specs)/changes/\(name)")
                let hits = try archive.filter { try isArchive($0, of: name) }.count
                if !isOpen && hits == 1 { continue }
                missing.append(name)
                why.append(
                    "\(name): "
                        + (isOpen
                            ? "still under \(specs)/changes/"
                            : hits == 0 ? "no archive directory" : "\(hits) archive directories"))
            }
            if !missing.isEmpty {
                return try answer(
                    "refuse", "not archived at \(revision.prefix(12)): " + why.joined("; "), 1, missing: missing)
            }
            return try answer("pass", "archived at \(revision.prefix(12))", 0)
        } catch let fail as Fail {
            return try answer("error", fail.message, 2)
        }
    }

    /// `^\d{4}-\d{2}-\d{2}-<name>$`: the `$` also stands before a line feed that ends the text.
    static func isArchive(_ directory: Str, of name: Str) throws -> Bool {
        guard let date = try Patterns.archiveDate.matchAtStart(directory) else { return false }
        let rest = directory.from(date.range.upperBound)
        return rest == name || rest == name + "\n"
    }
}

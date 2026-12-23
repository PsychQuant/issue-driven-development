import IDDSystem
import IDDText

/// The comments that tie a test to a spec
enum Marker {
    /// IDD's own, and Spectra's with the Scenario the Example stands under (#754)
    static func ofExample(_ capability: Str, _ scenario: Str, _ title: Str) -> [Str] {
        ["spec-example: \(capability) / \(title)"]
            + (scenario.isEmpty ? [] : ["spectra-scenario: \(capability) / \(scenario) / \(title)"])
    }

    /// Spectra's marker for a Scenario, for a requirement that has no Example (#754)
    static func ofScenarios(_ capability: Str, _ titles: [Str]) -> [Str] {
        titles.map { "spectra-scenario: \(capability) / \($0)" }
    }
}

/// Looks for markers in the files of a revision and of its submodules. One is made for a run, and keeps what it
/// learned about the submodules.
struct MarkerSearch {
    let top: Str
    let head: Str
    let specs: Str
    private let submodules: Submodules

    init(top: Str, head: Str, specs: Str) {
        (self.top, self.head, self.specs) = (top, head, specs)
        submodules = Submodules(top: top, specs: specs)
    }

    /// A directory to search at a revision; `link` is nil for the main repository.
    private struct Place {
        let directory: Str
        let revision: Str
        let prefix: Str
        let link: Submodules.Link?

        /// The path of the submodule, for a message
        var name: Str { prefix.prefix(prefix.count - 1) }
    }

    /// Does a file that counts carry one of the markers? A `Fail` when none does and a submodule could not be searched.
    mutating func finds(_ markers: [Str], for what: Str) throws -> Bool {
        let (file, unavailable) = try search(markers)
        if file != nil { return true }
        if unavailable.isEmpty { return false }
        let sorted = unavailable.sorted { ($0.path, $0.reason) < ($1.path, $1.reason) }
        var reasons = try sorted.prefix(5).map { path, reason in
            var path = Str(replacing: try path.fileSystemBytes())
            if path.count > 200 { path = path.prefix(200) + "..." }
            return "submodule \(path): \(reason)" as Str
        }
        if unavailable.count > 5 { reasons.append("and \(unavailable.count - 5) more") }
        throw Fail("cannot decide whether \(what) has a marker: " + reasons.joined("; "))
    }

    /// The first tracked file at head, outside the spec directory and not .md, with a line that ends in one of the
    /// markers, and the submodules that could not be searched.
    mutating func search(_ markers: [Str]) throws -> (file: Str?, unavailable: [(path: Str, reason: Str)]) {
        var unavailable: [(path: Str, reason: Str)] = []
        var visited: Set<[Str]> = []
        var pending = [Place(directory: top, revision: head, prefix: "", link: nil)]
        while let place = pending.popLast() {
            if let link = place.link {
                // A child is looked at only when the search reaches it.
                if link.state == nil { link.state = try submodules.state(link, place.directory) }
                if link.state == .inSpecs { continue }
                if case .unavailable(let reason) = link.state {
                    unavailable.append((place.name, reason))
                    continue
                }
            }
            let key = [try Paths.real(place.directory), place.revision]
            guard visited.insert(key).inserted else { continue }
            let known = submodules.known(key)
            if place.link != nil, known.lacksObjects == nil {
                known.lacksObjects = try submodules.lacksObjects(place.directory, place.revision)
            }
            let (file, died) = try grep(place, markers)
            if let file { return (file, unavailable) }
            let isUnreadable = place.link != nil && (known.lacksObjects! || died)
            if isUnreadable { unavailable.append((place.name, "its recorded commit could not be read")) }
            // An unreadable file does not hide the gitlinks of a tree that can still be listed.
            if known.links == nil { known.links = .some(try links(place)) }
            guard let links = known.links! else {
                if !isUnreadable { unavailable.append((place.name, "its recorded commit could not be read")) }
                continue
            }
            pending += links.filter { !(place.prefix + $0.path).hasPrefix(specs + "/") }.reversed().map { link in
                Place(
                    directory: Paths.join(place.directory, link.path), revision: link.commit,
                    prefix: place.prefix + link.path + "/", link: link)
            }
        }
        return (nil, unavailable)
    }

    private func git(_ place: Place, _ arguments: [Str], check: Bool = true) throws -> Command.Result {
        place.link == nil
            ? try Git.run(place.directory, arguments, check: check) : try Submodules.git(place.directory, arguments)
    }

    /// The file with a marker, and whether the search of a submodule ended before it was done
    private func grep(_ place: Place, _ markers: [Str]) throws -> (file: Str?, died: Bool) {
        // --no-recurse-submodules: with submodule.recurse set, git grep would walk the submodules itself, skip one that
        // is not checked out without saying so, and die on a recorded commit it cannot read.
        // -I: a binary file is reported as one line without a NUL ("Binary file … matches"), which never counted as a
        // marker; leaving those lines out makes the output nothing but `<file>\0<line>\n` records.
        // --no-color: with color.ui or color.grep on, the colour codes are part of the output and hide a marker or the
        // path that leaves a file out (#556).
        let result = try git(
            place,
            ["grep", "--no-recurse-submodules", "--no-color", "-I", "-z", "-F"] + markers.flatMap { ["-e", $0] }
                + [place.revision, "--", "."],
            check: false)
        if result.code != 0 && result.code != 1 {
            if place.link == nil { throw Fail("git grep failed: \(Git.shortErrors(result))") }
            // It printed as much as its worker threads got to: that output is not used, or the same repository would
            // answer ok on one run and error on the next.
            return (nil, true)
        }
        for (name, line) in Self.records(Str(replacing: result.output)) {
            let line = try Markdown.lines(line)[0]  // text after U+2028 stays on this line
            let start = place.revision + ":"
            let path = place.prefix + (name.hasPrefix(start) ? name.from(start.count) : name)
            if path.hasPrefix(specs + "/") || path.lower().hasSuffix(".md") { continue }
            let isMarked = try markers.contains { marker in
                try line.split(marker).dropFirst().contains { try Patterns.behindMarker.fullMatch($0) != nil }
            }
            if isMarked { return (path, false) }
        }
        return (nil, false)
    }

    /// The (file, line) pairs in the output of `git grep -I -z`, which is a run of `<file>\0<line>\n` records.
    ///
    /// A file name can hold a newline and a matched line cannot, so the name ends at the first NUL and the line at the
    /// next newline. Cutting the output at every newline put a match in `a\nb.sh` under the path `b.sh`, and the checks
    /// that leave out the spec directory and `.md` files then read the wrong path (#495).
    static func records(_ output: Str) -> [(name: Str, line: Str)] {
        var out: [(name: Str, line: Str)] = []
        var at = 0
        while let end = output.find("\0", from: at) {
            let lineEnd = output.find("\n", from: end + 1) ?? output.count
            out.append((output[at..<end], output[end + 1..<lineEnd]))
            at = lineEnd + 1
        }
        return out
    }

    /// The submodules that the tree of a place records, or nil when it cannot be listed
    private func links(_ place: Place) throws -> [Submodules.Link]? {
        let result = try git(place, ["ls-tree", "-r", "-z", place.revision])
        if result.code != 0 { return nil }
        return try result.output.parts(at: 0).filter { !$0.isEmpty }.compactMap { entry in
            let tab = entry.firstIndex(of: 0x09) ?? entry.endIndex
            let words = Str(replacing: entry[..<tab]).splitAtSpace()
            guard words.count == 3 else { throw ValueFailure("not enough values to unpack (expected 3, got \(words.count))") }
            guard words[0] == "160000" else { return nil }
            return Submodules.Link(path: Str(fileSystem: entry[tab...].dropFirst()), commit: words[2])
        }
    }
}

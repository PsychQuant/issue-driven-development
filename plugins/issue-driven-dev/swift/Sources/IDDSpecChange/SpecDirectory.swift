import IDDSystem
import IDDText

/// Which directory holds the specs: Spectra's own rule for `spec_dir:` in `.spectra.yaml`.
enum SpecDirectory {
    /// The directory named by the text of `.spectra.yaml`; nil is no file.
    static func named(in text: Str?) throws -> Str {
        guard let text else { return "openspec" }
        let values = try Markdown.lines(text).compactMap { try Patterns.specDirectory.matchAtStart($0)?[1] }
        guard let raw = values.last?.strip() else { return "openspec" }
        let value = try value(raw)
        let parts = value.replacing("\\", with: "/").split("/")
        let starts: [Str] = ["/", "-", ":"]
        if try value.isEmpty || starts.contains(where: value.hasPrefix) || parts.contains("..")
            || Patterns.drive.matchAtStart(value) != nil
        {
            throw Fail(".spectra.yaml spec_dir \(value.prefix(60).repr) must be a relative path inside the repository")
        }
        let directory = parts.filter { !$0.isEmpty && $0 != "." }.joined("/")
        if directory.isEmpty {
            throw Fail(".spectra.yaml spec_dir \(value.prefix(60).repr) names the repository root, not a directory inside it")
        }
        return directory
    }

    private static func value(_ raw: Str) throws -> Str {
        let quote = raw.prefix(1)
        if quote == "\"" || quote == "'" {  // a value in quotes is read whole; " #" starts a comment only outside quotes
            guard let end = raw.find(quote, from: 1) else {
                throw Fail(".spectra.yaml spec_dir \(raw.prefix(60).repr) has an unclosed quote")
            }
            let value = raw[1..<end]
            // An escape, a doubled quote, a space at an end or text after the quote: not guessed at (#493). Each of them
            // was read as another path, so the checks looked in a directory that Spectra does not use.
            if try (quote == "\"" && value.contains("\\")) || value != value.strip()
                || Patterns.behindQuote.fullMatch(raw.from(end + 1)) == nil
            {
                throw Fail(".spectra.yaml spec_dir \(raw.prefix(60).repr) cannot be read: write a plain relative path")
            }
            return value
        }
        if raw.hasPrefix("#") { return .empty }  // "spec_dir: # a comment" names nothing
        return raw.split(" #", most: 1)[0].strip()
    }

    static func at(_ revision: Str, _ top: Str) throws -> Str {
        let entry = try Git.text(top, "ls-tree", revision, "--", ".spectra.yaml").strip()
        if entry.isEmpty { return try named(in: nil) }
        let words = entry.splitAtSpace(most: 2)
        let (mode, kind) = (words[0], words[1])
        if kind != "blob" || (mode != "100644" && mode != "100755") {
            throw Fail(".spectra.yaml at \(revision.prefix(12)) is not a regular file (\(kind) \(mode))")
        }
        let result = try Git.run(top, "show", "\(revision):.spectra.yaml", check: false)
        if result.code != 0 { throw Fail("cannot read .spectra.yaml at \(revision.prefix(12))") }
        return try named(in: Str(replacing: result.output))
    }

    static func inWorkingTree(_ top: Str) throws -> Str {
        let path = Paths.join(top, ".spectra.yaml")
        if !Files.isThere(path) { return try named(in: nil) }
        // A directory or a symlink is not "no file", as at a revision.
        if Files.isLink(path) || !Files.isFile(path) { throw Fail("cannot read .spectra.yaml: it is not a regular file") }
        let text: Str
        do {
            text = try Files.readTextReplacing(path)
        } catch let failure as SystemFailure {
            throw Fail("cannot read .spectra.yaml: \(failure.reason)")
        }
        return try named(in: text)
    }
}

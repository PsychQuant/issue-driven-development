import IDDText

/// Every pattern of the program that is known before it runs. Each one is a row of `Tests/fixtures/make_python_text.py`,
/// written there the same way. A flag that Python gets as an argument stands in the pattern.
///
/// Some are written in another way than in `spec-change.py`: there a long run of blanks in a line is tried again from every
/// place in it, which would reach the match limit here. `*+` and `++` never give anything back. That each one matches the
/// same as the one of Python is checked by `REWRITTEN` in `make_python_text.py`.
enum Patterns {
    // names and numbers
    static let name = pattern(#"^[a-z0-9]+(?:-[a-z0-9]+)*$"#)
    static let issue = pattern(#"^[1-9][0-9]*$"#)
    static let commitID = pattern(#"^[0-9a-f]{40}([0-9a-f]{24})?$"#)
    static let nodeVersion = pattern(#"v?(\d+)\.(\d+)\.(\d+)\s*"#)
    static let repository = pattern(#"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+"#)

    // the lines of Markdown
    static let lineEnd = pattern(#"\r\n|\r|\n"#)  // those of CommonMark, not the ones of `splitLines()`
    static let fence = pattern(#"^\s*+(`{3,}|~{3,})(.*)$"#)  // any indentation: one inside a list item is a fence
    static let thematic = pattern(#"^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$"#)
    static let heading = pattern(#"^#{1,6} "#)
    static let headingToThird = pattern(#"^ {0,3}#{1,3} "#)
    static let section = pattern(#"^ {0,3}##[ \t]++((?:.*[^ \t\n])?)[ \t]*$"#)

    // specs
    static let specFile = pattern(#"[^/]+/spec\.md$"#)
    static let archiveDate = pattern(#"^\d{4}-\d{2}-\d{2}-"#)
    static let requirement = pattern(#"^ {0,3}### Requirement:\s*+((?:.*\S)?)\s*$"#)
    static let requirementLike = pattern(#"^ {0,3}###\s*Requirement\b"#)
    static let example = pattern(#"^##### Example:(.*)$"#)
    static let scenario = pattern(#"^#### Scenario:(.*)$"#)
    static let noCheck = pattern(#"^\s*+No executable check:(.*)$"#)
    static let behindMarker = pattern(#"\s*+(?:-->|\*/)?\s*+"#)

    // comments of an issue
    static let specLine = pattern(#"^ {0,3}\*\*Spec\*\*:(.*)$"#)
    static let complete = pattern(
        #"\s*+(?:<!-- idd:comment type=implementation-complete -->|## Implementation Complete(?![A-Za-z0-9_-]))"#)
    static let plan = pattern(#"\s*+## Implementation Plan(?=[ \t(\r\n]|$)"#)
    static let approvedPlan = pattern(#"\s*+## Implementation Plan \(Plan tier\)[ \t]*+\r?(?:\n|$)"#)
    static let planLine = pattern(#"^ {0,3}\*\*Spec plan\*\*:(.*)$"#)
    static let noChange = pattern(#"^no behaviour change( \([a-d]\))?$"#)
    static let proposed = pattern(#"^proposed \(change ([a-z0-9]+(?:-[a-z0-9]+)*)\)$"#)

    // deltas
    static let operation = pattern(#"(?i)^(ADDED|MODIFIED|REMOVED|RENAMED) Requirements$"#)
    static let renameLine = pattern(#"^\s*+(?:[-*]\s++)?(FROM|TO):\s*+((?:.*\S)?)\s*$"#)
    static let renameName = pattern(#"^###\s*Requirement:\s*"#)
    static let goodFrom = pattern(#"^[-*] FROM: ### Requirement: [^`]+$"#)
    static let goodTo = pattern(#"^\s+TO: ### Requirement: [^`]+$"#)
    static let notApplied = pattern(#"declares \d+ \w+ operation\(s\) but \d+ applied"#)
    // a trace block: its first line, lines that are neither a code fence, a heading nor another first line and do not end
    // a comment, and its end
    static let trace = pattern(
        #"(?m)^<!-- @trace\n((?:(?![^\S\n]*(?:`{3}|~{3})| {0,3}#{1,6} |<!-- @trace\r?\n|.*-->)[^\r\n]*\r?\n)*)-->"#)

    // files
    static let specDirectory = pattern(#"^spec_dir:(.*)$"#)
    static let behindQuote = pattern(#"\s*|\s+#.*"#)
    static let drive = pattern(#"^[A-Za-z]:"#)
    static let task = pattern(#"^\s*+[-*] \[[ xX~]\]\s++(\S(?:.*\S)?)\s*$"#)
    static let author = pattern(#"^(created_by|archived_by):[ \t]*+((?:.*[^ \t\n])?)[ \t]*<[^<>@\r\n]*+@[^<>\r\n]*+>[ \t]*$"#)

    /// One of the patterns above. That it can be read is a property of this file, not of what a user has.
    private static func pattern(_ text: String) -> Pattern { try! Pattern(text) }
}

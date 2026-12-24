import IDDSystem
import IDDText

/// The mechanical checks behind "every issue leaves a spec change" (#480): the program `scripts/spec-change.py`, moved
/// to Swift (#744). What each subcommand answers, and why, is written in the docstring of that file and in the
/// capability spec-on-every-issue. Both programs answer the same, byte for byte; until the callers use this one, a
/// change goes into both.
public enum SpecChange {
    /// The arguments behind `spec-change`; the result is the exit code.
    public static func run(_ arguments: [Str]) -> Int32 {
        let handlers: [Str: ([Str]) throws -> Int32] = [
            "declared": declared, "archived": archived, "links": links, "preflight": preflight, "ic": ic, "plan": plan,
            "archive-ref": archiveRef, "link-base": linkBase, "scrub-authors": scrubAuthors, "open-change": openChange,
            "tasks": tasks, "init": initialise, "delta-check": deltaCheck, "archive-settle": archiveSettle,
        ]
        guard let name = arguments.first, let handler = handlers[name] else {
            Program.printError(
                "spec-change: subcommand required: declared | archived | links | preflight | ic | plan | archive-ref | "
                    + "link-base | scrub-authors | open-change | tasks | init | delta-check | archive-settle")
            return 64
        }
        do {
            return try handler(Array(arguments.dropFirst()))
        } catch let usage as Usage {
            Program.printError("spec-change \(name): \(usage.message)")
            return 64
        } catch is OutputFailure {
            return 120  // what Python ends with when its last output cannot be written
        } catch let error as PythonError {
            // The Python program ends with a traceback here, and with the same exit code.
            Program.printError("spec-change \(name): \(error.typeName): \(error.message)")
        } catch {
            Program.printError("spec-change \(name): \(String(describing: error))")
        }
        return 1
    }
}

/// The command line is wrong: exit 64.
struct Usage: Error {
    let message: Str
    init(_ message: Str) { self.message = message }
}

/// Something could not be read or decided: the subcommand answers error (exit 2).
struct Fail: Error, Equatable {
    let message: Str
    init(_ message: Str) { self.message = message }
}

/// Prints one line of JSON and gives the exit code back.
func emit(_ object: JSONObject, _ code: Int32) throws -> Int32 {
    try Program.print(JSONValue.object(object).written(ascii: false))
    return code
}

/// The options of a call, each with one value.
struct Options {
    private var values: [Str: Str] = [:]

    init(_ arguments: [Str], allowed: Set<Str>, required: [Str]) throws {
        for at in stride(from: 0, to: arguments.count, by: 2) {
            let flag = arguments[at]
            guard allowed.contains(flag), values[flag] == nil, at + 1 < arguments.count, !arguments[at + 1].isEmpty else {
                throw Usage("unexpected or incomplete argument: \(flag)")
            }
            values[flag] = arguments[at + 1]
        }
        let missing = required.filter { values[$0] == nil }
        if !missing.isEmpty { throw Usage("missing " + missing.joined(", ")) }
        for flag in ["--ref", "--base", "--head"] as [Str] {
            if let value = values[flag], value.hasPrefix("-") {
                throw Usage("\(flag) must name a revision, not an option: \(value.prefix(40).repr)")
            }
        }
    }

    /// An option that is there: it is required, or the caller asked with `optional` before.
    subscript(_ flag: Str) -> Str { values[flag]! }
    func optional(_ flag: Str) -> Str? { values[flag] }

    /// The value of an option that has to be the name of a change
    func changeName(_ flag: Str) throws -> Str {
        guard try Patterns.name.matchAtStart(self[flag]) != nil else { throw Usage("\(flag) is not a change name") }
        return self[flag]
    }

    static let issueRule: Str = "--issue is not an issue number (a decimal number without a leading zero)"

    /// Is the value of `--issue` a number?
    func hasIssueNumber() throws -> Bool { try Patterns.issue.matchAtStart(self["--issue"]) != nil }
}

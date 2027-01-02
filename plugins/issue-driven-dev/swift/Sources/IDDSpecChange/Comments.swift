import IDDSystem
import IDDText

/// The comments of an issue as the REST API returns them
enum Comments {
    static let writers: Str = "writers"
    static let writersOrOperator: Str = "writers-or-operator"

    /// The comment objects in the text: one JSON array, or several printed one after another.
    static func read(_ text: Str) throws -> [JSONObject] {
        var comments: [JSONObject] = []
        var arrays = 0
        var at = 0
        while true {
            while at < text.count, Str.isSpace(text.units[at]) { at += 1 }
            if at == text.count {
                // gh exited 0 and printed nothing is not "no comments"
                if arrays == 0 { throw ValueFailure("empty: no JSON array") }
                return comments
            }
            let value: JSONValue
            (value, at) = try JSONReader.read(text, from: at)
            guard let items = value.array, items.allSatisfy({ $0.object != nil }) else {
                throw ValueFailure("not an array of comment objects")
            }
            comments += items.map { $0.object! }
            arrays += 1
        }
    }

    /// The comments in the file of `--comments`, or nil after a message to stderr
    static func read(_ options: Options, for command: Str) -> [JSONObject]? {
        do {
            return try read(Files.readText(options["--comments"]))
        } catch let error as PythonError {
            Program.printError("spec-change \(command): cannot read the comments: \(error.message.prefix(200))")
        } catch {
            Program.printError("spec-change \(command): cannot read the comments: \(String(describing: error))")
        }
        return nil
    }

    /// The rule for `--authors`: writers, or writers and the account running it (#840)
    static func rule(_ options: Options) throws -> (CommentAuthorRule, asksOperator: Bool) {
        let mode = options.optional("--authors") ?? writers
        guard mode == writers || mode == writersOrOperator else {
            throw Usage("--authors must be \(writers) or \(writersOrOperator)")
        }
        let asks = mode == writersOrOperator
        let rule = asks ? CommentAuthorRule(operatorLogin: CommentAuthorRule.loginOfGH) : CommentAuthorRule()
        return (rule, asks)
    }

    /// The newest comment that counts and whose body the pattern matches at its start
    static func newest(
        _ comments: [JSONObject], _ pattern: Pattern, _ rule: inout CommentAuthorRule
    ) throws -> (body: Str, comment: JSONObject)? {
        var chosen: (body: Str, comment: JSONObject)?
        for comment in comments {
            let body = comment["body"]?.string ?? .empty
            if try pattern.matchAtStart(body) != nil, try rule.counts(comment) { chosen = (body, comment) }
        }
        return chosen
    }
}

/// The `**Spec plan**:` line of an Implementation Plan
struct PlanLine {
    let form: Str
    var change: Str = .empty
    var reason: Str = .empty

    static let approvedForms: Set<Str> = ["change", "no-behaviour-change", "third-party-clone", "declined"]

    /// Whether a run went on with this plan without an answer: its `**Approval**:` line says so (#918)
    static func nobodyAnswered(_ body: Str) throws -> Bool {
        try Markdown.marked(body).lines.contains { try !$0.isFenced && Patterns.unanswered.matchAtStart($0.line) != nil }
    }

    static func read(_ body: Str) throws -> PlanLine {
        func invalid(_ reason: Str) -> PlanLine { PlanLine(form: "invalid", reason: reason) }
        let values = try Markdown.marked(body).lines.filter { !$0.isFenced }
            .compactMap { try Patterns.planLine.matchAtStart($0.line)?[1].strip() }
        guard let value = values.first else {
            return PlanLine(form: "none", reason: "the plan has no **Spec plan**: line outside a code block")
        }
        if values.count > 1 { return invalid("\(values.count) **Spec plan**: lines; there must be exactly one") }
        if value.hasPrefix("change ") {
            let name = value.from("change ".count).strip()
            if try Patterns.name.matchAtStart(name) != nil { return PlanLine(form: "change", change: name) }
            return invalid("not a change name: \(name.prefix(60).repr)")
        }
        if try Patterns.noChange.matchAtStart(value) != nil { return PlanLine(form: "no-behaviour-change") }
        if value == "third-party clone" { return PlanLine(form: "third-party-clone") }
        if value == Declaration.declined { return PlanLine(form: "declined") }
        if let match = try Patterns.proposed.matchAtStart(value) { return PlanLine(form: "proposed", change: match[1]) }
        return invalid("unknown form \(value.prefix(60).repr)")
    }
}

extension SpecChange {
    static func ic(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(arguments, allowed: ["--comments", "--authors"], required: ["--comments"])
        var (rule, _) = try Comments.rule(options)
        guard let comments = Comments.read(options, for: "ic") else { return 2 }
        if let chosen = try Comments.newest(comments, Patterns.complete, &rule) { try Program.print(chosen.body) }
        return 0
    }

    static func plan(_ arguments: [Str]) throws -> Int32 {
        let options = try Options(
            arguments, allowed: ["--comments", "--spec-change", "--authors"], required: ["--comments"])
        var (rule, asksOperator) = try Comments.rule(options)
        let wanted = options.optional("--spec-change")
        if wanted != nil { _ = try options.changeName("--spec-change") }
        guard let comments = Comments.read(options, for: "plan") else { return 2 }

        var line = PlanLine(
            form: "none",
            reason: "no Implementation Plan comment by a writer" + (asksOperator ? " or by the account running this" : ""))
        var (isApproved, isUnanswered, heading, id) = (false, false, Str.empty, JSONValue.null)
        if let chosen = try Comments.newest(comments, Patterns.plan, &rule) {
            line = try PlanLine.read(chosen.body)
            isApproved = try Patterns.approvedPlan.matchAtStart(chosen.body) != nil && PlanLine.approvedForms.contains(line.form)
            isUnanswered = try PlanLine.nobodyAnswered(chosen.body)
            heading = try Markdown.lines(chosen.body.stripStart())[0].strip()
            switch chosen.comment["id"] {
            case .integer(let digits)?: id = .integer(digits)
            case .bool(let value)?: id = .bool(value)  // in Python `True` is an integer
            default: break
            }
        }
        if let wanted, line.form != "invalid", line.form != "change" || line.change != wanted {
            let said = line.form == "change" ? "change \(line.change)" : line.form
            line = PlanLine(
                form: "mismatch", change: line.change,
                reason: "the caller handed over the change \(wanted), but the newest plan says \(said)")
        }
        return try emit(
            [
                "form": .string(line.form), "change": .string(line.change), "approved_plan": .bool(isApproved),
                "unanswered": .bool(isUnanswered), "heading": .string(heading), "comment_id": id,
                "reason": .string(line.reason),
            ], line.form == "invalid" || line.form == "mismatch" ? 1 : 0)
    }
}

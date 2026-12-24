import IDDText

/// Whose comment counts (#444, #840): the rule of `lib/commentauthor.py`, where the reasons are written.
///
/// A comment counts in exactly two cases. Its author can write to the repository: the association is OWNER, MEMBER or
/// COLLABORATOR. Or its author is the account that runs the pipeline, when the reader asks for that; `gh` is asked for
/// the login at most once, and only when a comment asked about is by somebody who cannot write.
public struct CommentAuthorRule {
    public static let trusted: Set<Str> = ["OWNER", "MEMBER", "COLLABORATOR"]

    private let operatorLogin: (() throws -> Str)?
    private var known: Str?

    /// `operatorLogin` nil: writers only.
    public init(operatorLogin: (() throws -> Str)? = nil) { self.operatorLogin = operatorLogin }

    public mutating func counts(_ comment: JSONObject) throws -> Bool {
        if Self.trusted.contains(Self.association(of: comment)) { return true }
        guard let operatorLogin else { return false }
        let me = try known ?? operatorLogin()
        known = me
        let who = Self.login(of: comment)
        return !me.isEmpty && !who.isEmpty && who.lower() == me.lower()
    }

    /// Under the name of REST, of `gh issue view`, or of ghread
    static func association(of comment: JSONObject) -> Str {
        let names: [Str] = ["author_association", "authorAssociation", "assoc"]
        return names.lazy.compactMap { comment[$0]?.string }.first ?? ""
    }

    static func login(of comment: JSONObject) -> Str {
        if let login = comment["login"]?.string { return login }
        let names: [Str] = ["user", "author"]
        return names.lazy.compactMap { comment[$0]?.object?["login"]?.string }.first ?? ""
    }

    /// The login of the account `gh` is signed in as, or "" when it cannot be read.
    public static func loginOfGH() throws -> Str {
        let result: Command.Result
        do {
            result = try Command(["gh", "api", "user", "--jq", ".login"], limit: 60).run()
        } catch is SystemFailure {
            return ""
        } catch is TimeoutFailure {
            return ""
        }
        // Python decodes both outputs, also when the command failed.
        let output = try Str(utf8: result.output)
        _ = try Str(utf8: result.errors)
        return result.code == 0 ? output.strip() : ""
    }
}

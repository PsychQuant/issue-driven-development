import IDDText

/// Is this a Claude Code cloud session? The Swift side of `scripts/lib/cloudsession.py` (#416): the same literal
/// comparison, from the environment only.
public enum CloudSession {
    /// True when `CLAUDE_CODE_REMOTE` is exactly `true`
    public static var isCurrent: Bool { Environment.current["CLAUDE_CODE_REMOTE"] == "true" }
}

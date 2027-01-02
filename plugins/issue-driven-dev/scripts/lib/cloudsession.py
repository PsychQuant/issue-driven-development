"""cloudsession.py — the Python side of cloud-session.sh (#416): is this a Claude Code cloud session?

The same two literal comparisons, from the environment only, never from a GitHub error. Every Python component of the
plugin asks here. Contract: references/claude-code-remote-tools.md.
"""

import os

GRAPHQL = "GitHub GraphQL is blocked in a Claude Code cloud session (CLAUDE_CODE_REMOTE=true)"
NO_MERGE = ("a Claude Code cloud session (CLAUDE_CODE_REMOTE=true) stops at verified: it never merges, pushes to the "
            "default branch or closes an issue — review the pull request, merge it, then run /idd-close")

NO_REST = ("rest mode (/idd-all without an issue number) does not run in a Claude Code cloud session "
           "(CLAUDE_CODE_REMOTE=true): it reads the open issues through GitHub GraphQL, which is blocked there, and it "
           "merges and closes on its own — name one issue (/idd-all #N), which ends with a pull request at verified, or run "
           "rest mode from a local session")
NO_CHAIN = ("--in-chain does not run in a Claude Code cloud session (CLAUDE_CODE_REMOTE=true): it commits without pushing, and "
            "the commits are lost with the container — name one issue (/idd-all #N), or run /idd-all-chain from a local "
            "session")
NO_NO_PR = ("--no-pr does not run in a Claude Code cloud session (CLAUDE_CODE_REMOTE=true): a cloud run always ends with a "
            "pull request, because commits that stay on a local branch are lost with the container — give the same command "
            "without --no-pr, or run it from a local session")


def is_cloud():
    """True iff CLAUDE_CODE_REMOTE is exactly `true`."""
    return os.environ.get("CLAUDE_CODE_REMOTE") == "true"


def needs_graphql(args):
    """Whether gh reaches GitHub through GraphQL with these arguments: everything but `gh api <a REST path>`.
    `gh auth token` and the like read only local files, but none of the helpers that ask here uses them."""
    return args[:1] != ["api"] or "graphql" in args[1:2]

"""commentauthor.py — whose comment counts (#444, #840).

One rule for every reader that picks "the newest comment of a kind" from an issue. A comment counts in exactly two
cases, and nothing else about a comment makes it count:

  1. its author can write to the repository: `author_association` is OWNER, MEMBER or COLLABORATOR (on a public
     repository anyone can comment, so the other associations are strangers);
  2. its author is the account running the pipeline. On a repository that account cannot write to (a fork
     workflow, `github_repo` pointing upstream) its own comments have the association NONE. Nobody else can post
     under that login.

A reader chooses whether case 2 applies to it (closed list; a reader that is not named here reads writers only):

  the Diagnosis (lib/diagnosis.py: the actionability gate, rest mode, the close stage)     cases 1 and 2
  the record of the CI gate for a commit (lib/openpr.py: rest mode, the close stage)        cases 1 and 2
  the same record as the evidence for one platform (lib/platforms.py, #919), which also asks that the
      account can write: a member or a collaborator may only be able to read                cases 1 and 2
  the Decision that approves a merge (`close-stage.py run --accept-report`, which also asks that it be
      the account of a person, not of a GitHub App, #890)                                  cases 1 and 2
  `spec-change.py plan` and `ic` called with `--authors writers-or-operator`
      (idd-implement and the spec contract for the plan, idd-verify for the Implementation Complete)   cases 1 and 2
  `spec-change.py ic` as the close gate calls it (idd-close Step 1.57)                      case 1
  `meeting-deliverable.py` (the meeting gate of idd-close, and idd-plan's look for a
      Meeting Plan that is there already)                                                   case 1

The two close gates keep case 1: closing needs write access, so the account that closes is a writer and case 2
would add nothing there, and a gate that guards a close is not widened without a need.

The login of the account running the pipeline comes from the caller or from `gh api user`, asked at most once per
Rule and only when a candidate comment is by an author who cannot write. A lookup that fails, and an empty login,
match no comment.
"""

import subprocess

TRUSTED = ("OWNER", "MEMBER", "COLLABORATOR")


def association(comment):
    """The author's association, under the REST name, the porcelain name, or ghread's."""
    for key in ("author_association", "authorAssociation", "assoc"):
        if isinstance(comment.get(key), str):
            return comment[key]
    return ""


def login(comment):
    """The author's login: `login`, or the REST `user.login`, or the porcelain `author.login`."""
    if isinstance(comment.get("login"), str):
        return comment["login"]
    for key in ("user", "author"):
        who = comment.get(key)
        if isinstance(who, dict) and isinstance(who.get("login"), str):
            return who["login"]
    return ""


def gh_login():
    """The login of the account `gh` is signed in as, or "" when it cannot be read."""
    try:
        got = subprocess.run(["gh", "api", "user", "--jq", ".login"], capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return ""
    return got.stdout.strip() if got.returncode == 0 else ""


class Rule:
    """The rule for one read of an issue's comments. `operator` is None (writers only), the login of the account
    running the pipeline, or a function that returns it (called at most once, and only when a comment asked about
    is by an author who cannot write). Ask `counts` only about candidate comments, so that gh is not asked for an
    issue whose candidates are all by writers."""

    def __init__(self, operator=None):
        self._operator, self._me = operator, None

    def counts(self, comment):
        if association(comment) in TRUSTED:
            return True
        if self._operator is None:
            return False
        if self._me is None:
            self._me = (self._operator() if callable(self._operator) else self._operator) or ""
        who = login(comment)
        return bool(self._me and who and who.lower() == self._me.lower())

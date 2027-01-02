"""receipt.py — the receipt a /idd-all run leaves in its pull request (#903): its words, its form, how it is read.

The receipt is one section of the text of the pull request, between two markers: a few lines for a person, the questions of
the run, and one JSON object for a program (references/run-receipt.md). Every word in it comes from the tables below, and
the reason is always a class: text of a report or of an error is never copied into a public pull request.

It is information. No gate of IDD reads it, and nothing in it says that a change may be merged. Whoever reads it checks who
opened the pull request: anyone can write such a section into a pull request of their own.
"""

import json
import re

SCHEMA = "idd-receipt/1"
BEGIN, END = "<!-- idd:receipt -->", "<!-- /idd:receipt -->"
# In the message of the one empty commit of a pull request that holds only a receipt. A branch whose own commits all have
# this line and change no file holds no work (only_receipts).
TRAILER = "Idd-Receipt: no file is changed"

# In the text of every stopped run: the words by which openpr.waits leaves a pull request to a person.
NO_MERGE = "/idd-all will not merge this PR as it is; a person decides."

STEPS = ("diagnose", "implement", "verify", "ci", "merge", "close")   # what a run does, in order

# A run that stopped before it opened its ordinary pull request: class -> (who is needed, what it means, how it goes on). The
# step it stopped at is no part of the class: one class can come at several steps, so the caller says it. The pull request is a draft. Closed list; the table of the spec idd-run-receipt.
AGAIN = "run /idd-all for this issue again: it goes on with this branch and this pull request"
STOPPED = {
    "blocked": ("person", "the issue has something under its Blocking heading", "clear what blocks the issue, then " + AGAIN),
    "open-question": ("person", "the issue has a question only a person can answer", "answer it on the issue, then " + AGAIN),
    "diagnosis-unusable": ("person", "there is no Diagnosis the run can go by", "run /idd-diagnose for this issue, then " + AGAIN),
    "premise-in-doubt": ("person", "the Diagnosis says that the premise of the issue may no longer hold", "decide whether the work is still wanted, then " + AGAIN),
    "ci-not-configured": ("person", "the local CI gate has no usable command here", "configure the CI gate of this clone (ci.command or ci.mode), then " + AGAIN),
    "spec-stopped": ("person", "the specification of the change could not be written or checked", "look at the report of the run, then " + AGAIN),
    "implement-stopped": ("person", "the implementation was not finished", "look at the commits, then " + AGAIN),
    "verify-stopped": ("retry", "no verify judged the commits: a tool or its quota was missing", AGAIN),
    "verify-unfinished": ("person", "the verify loop ended without an answer the run can go by", "look at the newest verify report on the issue, then " + AGAIN),
    "ci-failed": ("person", "the local CI gate failed on this commit", "repair what the CI record on the issue names, then " + AGAIN),
    "ci-timeout": ("person", "the local CI gate ran out of time on this commit", "look at the CI record on the issue, then " + AGAIN),
    "ci-error": ("person", "the local CI gate could not run", "look at the CI record on the issue, then " + AGAIN),
    "review-request": ("person", "an ordinary pull request would notify a person, and nobody agreed to that", "look at the change; press Ready for review when it may ask for reviews"),
    "other": ("person", "the run stopped before its end", "look at the report of the run, then " + AGAIN),
}
# A run that opened its ordinary pull request (Phase 5): class -> the same.
HANDED = {
    "to-close-stage": ("merge", "nothing", "verify passed, and the run goes on to its close stage", "nothing: the run goes on"),
    "review": ("merge", "person", "verify passed, and the run was asked to leave the merge to a person", "look at the change and merge it, then run /idd-close for this issue"),
    "repo-setting": ("merge", "person", "verify passed, and the setting of the repository for merges leaves it to a person or cannot be read", "look at the change and merge it, then run /idd-close for this issue"),
    "cloud-session": ("merge", "person", "verify passed in a cloud session, which merges nothing", "look at the change and merge it, then run /idd-close for this issue"),
    "findings-left": ("verify", "person", "the newest verify report has findings that are not repaired", "repair them, then " + AGAIN),
    "needs-decision": ("verify", "person", "the newest verify report has something only a person can settle", "answer it on the issue, then " + AGAIN),
    "stop-mode": ("verify", "person", "the stop mode ended the verify loop without a merge", "look at the newest verify report on the issue"),
    "verify-unreadable": ("verify", "person", "the newest verify report cannot be used", "look at it on the issue, then " + AGAIN),
}
# What the close stage did (its result): class -> the same. `merged` and `pushed` are not stops.
CLOSED = {
    "merged-and-closed": ("close", "nothing", "the change is merged and the issue is closed", "nothing"),
    "close-unfinished": ("close", "person", "the change is merged, and the issue is still open", "run /idd-close for this issue"),
    "merge-unconfirmed": ("merge", "person", "the merge may have happened and could not be confirmed", "look whether this pull request is merged"),
    "review": HANDED["review"],
    "repo-setting": HANDED["repo-setting"],
    "verify-not-accepted": ("verify", "person", "the verify gate did not accept the newest report", "look at the newest verify report on the issue, then " + AGAIN),
    "ci-failed": ("ci", "person", "a check of this commit failed", "look at the checks; the run tries the same commit again only when a person asks for it"),
    "ci-unfinished": ("ci", "retry", "the checks of this commit gave no answer in time", "when they are done, " + AGAIN),
    "commit-text": ("merge", "person", "a commit or the text of the pull request names an issue in a way the run does not merge", "correct the text, then " + AGAIN),
    "branch-behind": ("merge", "retry", "the default branch got new commits during the run", AGAIN),
    "publishes": ("merge", "person", "the merge would publish or change CI, which a person does", "look at the change and merge it, then run /idd-close for this issue"),
    "someone-else": ("merge", "person", "someone else wrote or changed something during the run", "look at what they wrote, then merge, or " + AGAIN),
    "intent-unconfirmed": ("merge", "person", "nobody confirmed what the issue means", "answer what is open on the issue, then " + AGAIN),
    "unanswered-question": ("merge", "person", "a question of the run that decides the merge has no answer", "answer it, then " + AGAIN),
    "merge-refused": ("merge", "person", "GitHub did not take the merge", "look at the rules of the branch and at this pull request"),
    "other": ("merge", "person", "the close stage stopped", "look at the report of the run, then " + AGAIN),
}
# Which class a reason of close-stage.py run is. The first that matches; what no line knows is `other`.
CLOSE_REASONS = (
    (r"^--review", "review"),
    (r"^repository setting ", "repo-setting"),
    (r"waits for a maintainer's decision|^guardrail 1 |cross-model seat", "verify-not-accepted"),
    (r"^guardrail 2 ", "ci-unfinished"),   # a failed commit is told by the result's own field, not by the words
    (r"^guardrail [34] |do not reference #|close keyword", "commit-text"),
    (r"is behind ", "branch-behind"),
    (r"publishes on push|edits CI|merge queue", "publishes"),
    (r"^question |question list", "unanswered-question"),
    (r"intent not confirmed|premise of the issue|a skipped confirmation|has no write access", "intent-unconfirmed"),
    (r"commented on|edited the|someone closed|was deleted|changes requested|is a draft| the issue after| reviewed ", "someone-else"),
    (r"^merge — gh pr merge failed|is still OPEN after gh pr merge", "merge-refused"),
)
# What is not delivered, and why: the report says so and no pull request is opened or changed. Closed list.
WITHHELD = {
    "security": "a security finding: a pull request would tell everyone about it",
    "privacy": "the commits or the text may hold something private",
    "show-first": "a person has to see it first, and nobody is here",
    "other-account": "the open pull request of this branch is another account's",
    "closed-by-person": "the pull request of this branch was closed without a merge: it is not opened again",
    "declined": "a person said no to it in this run",
    "no-write-access": "this account cannot write to the repository",
    "replaced": "another run of this issue took this one over",
}
NOT_BEGUN = {
    "not-started": "the run had not begun to work on the issue",
    "parking-lot": "a person put the issue off",
    "meeting": "a meeting has no branch and no pull request",
    "direct-commit": "the run works without pull requests",
    "in-chain": "/idd-all-chain opens the pull request of the cluster",
}


def close_class(result, closed):
    """The class of a result of close-stage.py run. `closed`: whether the issue was confirmed closed."""
    status, why = result.get("status"), str(result.get("reason") or "")
    if status in ("merged", "pushed"):
        return "merged-and-closed" if closed else "close-unfinished"
    if status == "merge-unconfirmed":
        return status
    if why.startswith("guardrail 2 ") and (result.get("ci_failed_commit") or result.get("rerun") == "person"):
        return "ci-failed"
    return next((word for rx, word in CLOSE_REASONS if re.search(rx, why)), "other")


def receipt(kind, reason, stage=None, draft=False, drafted=None, **facts):
    """The object of a receipt: `kind` is stopped, handed or closed; `facts` are the fields the caller read. `stage`: the step
    a stopped run stopped at. `draft`: whether the pull request is one. `drafted`: how a run of IDD made it a draft, which is
    "opened" or the id of GitHub's event, and None for a draft of a person (openpr.draft_of_a_run reads it)."""
    step, needs, means, go_on = (stage, *STOPPED[reason]) if kind == "stopped" else {"handed": HANDED, "closed": CLOSED}[kind][reason]
    done = reason == "merged-and-closed"
    return {"schema": SCHEMA, **facts, "stage": step,
            "outcome": "done" if done else "running" if reason == "to-close-stage" else "waiting",
            "reason": reason, "not_done": [] if done else list(STEPS[STEPS.index(step):]), "needs": needs, "next": go_on,
            "draft": bool(draft), "drafted": drafted if draft else None, "_means": means, "_stopped": kind == "stopped"}


def section(data, questions=""):
    """The section of the pull request for one receipt."""
    data = dict(data)
    means, stopped, done = data.pop("_means"), data.pop("_stopped"), data["outcome"] == "done"
    verify = data.get("verify") or {"state": "not run"}
    lines = [BEGIN, "## Run receipt", "",
             "The newest state of the `/idd-all` run. It goes before what is written above it.", "",
             f"- {'Ended' if done else 'State'}: `{data['reason']}` — {means}."]
    if stopped:
        lines.append("- **This issue is not solved by this pull request.** " + (
            "It holds the commits the run had made." if data["changes"] else
            "No file is changed here: it only carries this receipt.") + f" {NO_MERGE}")
    if data.get("uncommitted"):
        lines.append("- The folder of the run holds changes that are not committed. They are not here.")
    lines += [f"- Verify: {verify['state'].replace('_', ' ')}.",
              f"- Not done: {', '.join(data['not_done']) or 'nothing'}.",
              f"- Waits for: {data['needs']}. Next: {data['next']}."]
    if questions:
        lines += ["", "### Questions of the run", "", questions.rstrip("\n")]
    return "\n".join(lines + ["", "```json", json.dumps(data, ensure_ascii=False, indent=1), "```", END])


SECTION_RE = re.compile(r"(?ms)^%s[ \t]*$.*?^%s[ \t]*$" % (re.escape(BEGIN), re.escape(END)))


def put(body, text):
    """`body` with the section `text` in the place of the one it has, or after everything else."""
    body = (body or "").replace("\r\n", "\n").rstrip("\n")
    found = list(SECTION_RE.finditer(body))
    if not found:
        return (body + "\n\n" if body else "") + text + "\n"
    last = found[-1]
    return body[:last.start()] + text + body[last.end():] + "\n"


def halted(body):
    """The text of a pull request an earlier run handed over, now that a later one stopped: its line about the verify gate
    promised what does not hold any more, for example that /idd-all merges it next."""
    keep = list(SECTION_RE.finditer(body or ""))
    inside = lambda m: any(k.start() <= m.start() < k.end() for k in keep)
    for rx, text in ((r"(?mi)^(?:[-*>] *)?Verify gate\b.*$", "Verify gate: a later run stopped before its end (see the run receipt). " + NO_MERGE),
                     (r"(?m)^- \[x\] Verify\b.*$", "- [ ] Verify — see the run receipt")):
        body = re.sub(rx, lambda m: m.group(0) if inside(m) else text, body or "")
        keep = list(SECTION_RE.finditer(body))
    return body


def no_draft_now(body):
    """`body` with a receipt that says that the pull request is no draft any more; '' when it holds no receipt."""
    data, _ = parse(body)
    if not data:
        return ""
    data.update(draft=False, drafted=None)
    found = SECTION_RE.search(body.replace("\r\n", "\n"))
    new = re.sub(r"(?ms)^```json\n.*?^```$", lambda _: "```json\n" + json.dumps(data, ensure_ascii=False, indent=1) + "\n```", found.group(0))
    body = body.replace("\r\n", "\n")
    return body[:found.start()] + new + body[found.end():]


def parse(body):
    """(the object of the receipt, "") or (None, why there is none that can be read)."""
    found = SECTION_RE.findall((body or "").replace("\r\n", "\n"))
    if len(found) != 1:
        return None, "no receipt" if not found else "more than one receipt"
    blocks = re.findall(r"(?ms)^```json\n(.*?)^```$", found[0])
    try:
        data = json.loads(blocks[-1]) if blocks else None
    except ValueError:
        data = None
    if not isinstance(data, dict):
        return None, "the receipt holds no JSON object"
    if data.get("schema") != SCHEMA:
        return None, f"the receipt has another schema than {SCHEMA}"
    return data, ""


def only_receipts(run_git, base, tip):
    """Whether the commits of `tip` that `base` does not have hold no work: there is one, every one of them (merges aside)
    has the line TRAILER and changes no file, and together they change none. Anything git does not answer is work.
    `run_git(args)` gives (exit code, stdout)."""
    rc, out = run_git(["log", "--no-merges", "--format=%x1e%B%x1f", "--name-only", f"{base}..{tip}", "--"])
    entries = [e.split("\x1f") for e in out.split("\x1e")[1:]] if rc == 0 else []
    if not entries or not all(len(e) == 2 and TRAILER in e[0].splitlines() and not e[1].strip() for e in entries):
        return False
    return run_git(["diff", "--quiet", f"{base}...{tip}", "--"])[0] == 0

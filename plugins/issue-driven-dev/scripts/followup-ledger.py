#!/usr/bin/env python3
"""followup-ledger.py — the follow-up ledger of a verified issue (#753).

idd-verify files each finding it classifies `Follow-up` as an issue. The ledger
is one comment on the verified issue that records, across verify rounds, which
finding became which issue, so that a later round does not file a second issue
for a finding an earlier round already filed (capability verify-followup-ledger).

Three commands, each prints one JSON line:

    read  --repo O/R --issue N [--comments FILE] [--me LOGIN]
        {"status": "found" | "none" | "error", "comment_id", "author", "editable",
         "writer", "rounds", "rows", "legacy", "reason"}
        exit: found 0 · none 0 · error 3 (legacy is still listed: the coordinator
        matches against it before it files anything; it is null when the comments, or
        the write access of an author, could not be read)
        writer: whether the session account can write to the repository (true, false,
        or null when that could not be read). Only true lets Step 5b file or post.

    apply --repo O/R --issue N --report-id ID --decisions FILE --out FILE
          [--titles FILE] [--comments FILE] [--me LOGIN]
        {"status": "ok" | "error", "action": "create" | "edit", "comment_id",
         "round", "assigned", "imported", "pending", "reason"}
        exit: ok 0 · error 3 (the output file is not written)
        pending: every row that is recorded and has no issue yet, as {"id", "marker"};
        the marker is the line to put into the body of the issue filed for it.
        reason: with ok it is empty, or it names the rows for which an entry of `new` gives an
        issue, an outcome or a reason that was not taken, and the key it belongs in (#895).

    pending --repo O/R --issue N [--comments FILE]
        {"status": "ok" | "error", "rows": [{"id", "marker", "found", "issues", "reason"}], "reason"}
        exit: ok 0 · error 3
        For each pending row of the ledger, the issues of the repository whose body
        holds its marker (closed ones too): found is one, none, many or unknown.

A usage error exits 64.

A finding is recorded before its issue is filed (#768): a row with the outcome
pending is written and posted first, the issue is created with the row's marker
in its body, and a second apply gives the row its number. A run interrupted in
between leaves a pending row, and `pending` finds its issue again by the marker.
Only `one` is an answer: none, many and unknown all mean "do not file", because a
search that found nothing cannot be told from a write whose result is not known.

This helper computes and never writes to GitHub: idd-verify posts the file
`apply` wrote, through gh-egress.sh (`comment` for the action create,
`edit-comment` for the action edit). It runs gh only to read the comments of
the issue, the login of the session, and the permission of an account (below).

What makes a comment the current ledger: its first non-empty line begins with
the marker, its author can write to the repository, and it is the newest such
comment. Anyone can post a comment that carries the marker on a public
repository, hence the author check. Write access is decided in two steps (#771):
the association of the comment (OWNER, MEMBER or COLLABORATOR) is a first filter
that costs no call, and then the permission GitHub reports for the author
(ghread.can_write, asked once for each login in a run). The association alone
is not enough: a member of an organisation is MEMBER on every repository of it,
also on one the member can only read. A permission that cannot be read is not
"no ledger": read then answers error with legacy null, and nothing is filed. The
newest and not the oldest, because a ledger is rewritten in place only by the
account that posted it: /idd-all's close stage stops a run when a comment of
another account was edited after the run began (lib/intent.py, check_others),
so a session that finds another account's ledger posts a new one that carries
every row.

The rows are read from the JSON on the first line, never from the table: the
table holds titles written by reviewers.
"""

import importlib.util
import json
import os
import re
import sys
import urllib.parse

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
from ghread import Stop, TRUSTED, can_write, gh_json, gh_paginated, session_login, ts  # noqa: E402

MARKER = "<!-- idd:followup-ledger v1 "
HEADING = "### Follow-up Findings Filed"     # no version and no issue number in it (#511)
LEGACY_HEAD = "### Follow-up Findings Filed"
LIMIT = 60000        # GitHub refuses a comment over 65536 characters
TITLE_WIDTH = 120
OUTCOMES = ("filed", "skipped-a", "not-filed", "parked-b", "parked-c")
PENDING = "pending"                         # recorded, its issue not yet known: the row waits for a number (#768)
NO_ISSUE = ("skipped-a", "not-filed", PENDING)       # outcomes of a row that has no issue
DECISION_KEYS = {"matched", "new", "bypass", "refuted", "filed", "retitle", "legacy", "pending", "not_filed", "keys"}
KEY_PHRASE = "idd:followup-key v1 {issue}-{row}"        # what the search looks for
KEY_MARKER = "<!-- " + KEY_PHRASE + " -->"              # the line in the body of the follow-up issue
SEARCH_PAGE = 100
KEY_RE = re.compile(r"^[A-Za-z0-9._-]{1,40}\Z")     # the key of a finding within its report
SEVERITY_RE = re.compile(r"^[A-Za-z0-9-]{1,12}\Z")     # \Z, not $: $ also matches before a final line break
REASON_WIDTH = 200
FENCE_RE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
HEAD_RE = re.compile(r"^ {0,3}#{1,6}(\s|$)")
INDENTED_RE = re.compile(r"^(?: {4}|\t)")
FILED_RE = re.compile(r"^Filed: (#[1-9][0-9]{0,11}(?:, #[1-9][0-9]{0,11})*)(?![0-9])")     # the list ends where it ends: at a space, a full stop, the line end
PARKED_RE = re.compile(r"^Skipped: \([bc]\) .*?filed as #([1-9][0-9]{0,11})\b")
BYPASSES = {None: None,
            "env-skip": "Skipped (AI_LOW_BAR_ISSUE_FILING=false — reverted to 3-option ask, user chose skip)",
            "unattended-skip": "Skipped (unattended mode + AI_LOW_BAR_ISSUE_FILING=false → implicit (a) skip)"}
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\Z")
NUM_RE = re.compile(r"^[1-9][0-9]*\Z")
LOGIN_RE = re.compile(r"^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})(?:\[bot\])?\Z")     # what goes into a request path
ROW_ID_RE = re.compile(r"^F([1-9][0-9]*)\Z")
ROW_KEYS = ("id", "issue", "title", "first", "last", "outcome")
OPTIONS = {"read": ({"--repo", "--issue", "--comments", "--me"}, ("--repo", "--issue")),
           "pending": ({"--repo", "--issue", "--comments"}, ("--repo", "--issue")),
           "apply": ({"--repo", "--issue", "--report-id", "--decisions", "--out", "--titles", "--comments", "--me"},
                     ("--repo", "--issue", "--report-id", "--decisions", "--out"))}


MISSING = object()


class Usage(Exception):
    pass


class Fail(Exception):
    """The ledger cannot be read or written as asked: status error, exit 3."""


class Unknown(Fail):
    """Whether an account can write could not be read: which comments count is then not known."""


def writes(repo, login):
    """Whether the account can write to the repository, as GitHub reports it: True or False. Raises Unknown when
    the answer cannot be read. One call for each login in a run (ghread keeps the answers)."""
    if not LOGIN_RE.match(login or ""):
        return False        # a deleted account, or text that is no login: never put into a request path
    try:
        return bool(can_write(repo, login))
    except Stop:
        raise Unknown(f"the write access of {login} could not be read, so it is not known which comments count")


def trusted(repo, comment):
    """Whether a comment is by an account that can write: the association first (no call), then the permission."""
    return comment["assoc"] in TRUSTED and writes(repo, comment["login"])


def parse(argv):
    if not argv or argv[0] not in OPTIONS:
        raise Usage("usage: followup-ledger.py <read|apply|pending> --repo O/R --issue N ...")
    allowed, required = OPTIONS[argv[0]]
    opts, rest = {}, argv[1:]
    if len(rest) % 2:
        raise Usage(f"{argv[0]}: an option has no value")
    for name, value in zip(rest[::2], rest[1::2]):
        if name not in allowed or name in opts:
            raise Usage(f"{argv[0]}: unexpected or repeated option {name}")
        opts[name] = value
    for name in required:
        if name not in opts:
            raise Usage(f"{argv[0]}: missing {name}")
    if not REPO_RE.match(opts["--repo"]):
        raise Usage("--repo must be owner/name")
    for name in ("--issue", "--report-id"):
        if name in opts and not NUM_RE.match(opts[name]):
            raise Usage(f"{name} must be a positive integer")
    return argv[0], opts


def is_count(value):
    return isinstance(value, int) and not isinstance(value, bool) and value >= 0


def is_issue(value):
    return is_count(value) and value > 0


def is_bypass(value):
    # A list or an object cannot be looked up in BYPASSES (TypeError), so the type is checked first.
    return value is None or (isinstance(value, str) and value in BYPASSES)


def text_ok(value):
    """A string that can be written to the comment: one that UTF-8 can encode (a lone surrogate cannot)."""
    try:
        value.encode("utf-8")
    except UnicodeEncodeError:
        return False
    return True


def is_severity(value):
    return value is None or (isinstance(value, str) and bool(SEVERITY_RE.match(value)))


def is_reason(value):
    return value is None or (isinstance(value, str) and bool(value.strip()) and "\n" not in value and "\r" not in value
                             and len(value) <= REASON_WIDTH and text_ok(value))


def load_json(path, what):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError) as exc:
        raise Fail(f"could not read {what}: {exc.__class__.__name__}")


def load_comments(opts):
    """The comments of the issue, oldest first, each as {id, login, assoc, created_at, body}."""
    if "--comments" in opts:
        raw = load_json(opts["--comments"], "the comments file")
    else:
        try:
            raw = gh_paginated(f"repos/{opts['--repo']}/issues/{opts['--issue']}/comments",
                               "[.[] | {id, login: .user.login, assoc: .author_association, created_at, body}]",
                               f"the comments of #{opts['--issue']}")
        except Stop as exc:
            raise Fail(str(exc))
    if not isinstance(raw, list):
        raise Fail("the comments are not a list")
    out = []
    for c in raw:
        if not isinstance(c, dict):
            raise Fail("a comment is not an object")
        user = c.get("user") if isinstance(c.get("user"), dict) else {}

        def text(*values):
            # The first value that is present. It must be text: 0, false and [] are damage, not "no value".
            for value in values:
                if value is not MISSING:
                    if not isinstance(value, str):
                        raise Fail("a comment has a login, an association, a time or a body that is not text")
                    return value
            return ""

        # A deleted account has no user object, so a login may be absent or null; the other three may not be null.
        login = c.get("login") if c.get("login") is not None else user.get("login")
        login = "" if login is None else login
        if not isinstance(login, str):
            raise Fail("a comment has a login, an association, a time or a body that is not text")
        out.append({"id": c.get("id"), "login": login,
                    "assoc": text(c.get("assoc", MISSING), c.get("author_association", MISSING)),
                    "created_at": text(c.get("created_at", MISSING)), "body": text(c.get("body", MISSING))})
    try:
        return sorted(out, key=lambda c: ts(c["created_at"]))
    except Exception:
        raise Fail("a comment has a time that cannot be read")


def session(opts):
    if "--me" in opts:
        return opts["--me"]
    try:
        return session_login()
    except Stop as exc:
        raise Fail(str(exc))


def first_line(body):
    """The first line that is not blank, as written: its indentation is kept, so that an indented block,
    which Markdown shows as code, begins with spaces and is neither a ledger nor an unmarked comment."""
    for line in body.lstrip("\ufeff").split("\n"):
        if line.strip():
            return line.rstrip("\r")
    return ""


def decode(line):
    """The data of a marked first line, checked field by field. Raises Fail with what is wrong."""
    if not line.rstrip().endswith("-->"):
        raise Fail("the first line of the ledger does not end with -->")
    text = line.rstrip()[len(MARKER):-len("-->")]
    try:
        data = json.loads(text)
    except (ValueError, RecursionError):
        raise Fail("the data on the first line of the ledger is not JSON that can be read")
    if not isinstance(data, dict) or not isinstance(data.get("rounds"), list) or not isinstance(data.get("rows"), list):
        raise Fail("the data on the first line of the ledger has no rounds and rows lists")
    rounds, rows, seen, keyed = [], [], set(), set()
    for i, r in enumerate(data["rounds"], 1):
        if not isinstance(r, dict) or r.get("r") != i or not is_issue(r.get("report")) or not is_bypass(r.get("bypass")):
            raise Fail("a round of the ledger is not numbered in order, names no report, or has an unknown bypass")
        if any(x["report"] == r["report"] for x in rounds):
            raise Fail("a report of the ledger is listed in two rounds")
        seen_rows = r.get("seen", {})
        if not isinstance(seen_rows, dict) or not all(
                isinstance(k, str) and KEY_RE.match(k) and isinstance(v, str) for k, v in seen_rows.items()):
            raise Fail("a round of the ledger has a list of matched findings that is not readable")
        rounds.append({"r": i, "report": r["report"], "bypass": r.get("bypass"), "seen": dict(seen_rows)})
    for row in data["rows"]:
        # Every key the rest of the helper indexes must be present: a missing one is a damaged ledger,
        # reported with a reason, not a KeyError (verify round 1 of #753).
        ok = (isinstance(row, dict) and all(k in row for k in ROW_KEYS)
              and isinstance(row["id"], str) and ROW_ID_RE.match(row["id"])
              and row["id"] not in seen and isinstance(row["title"], str) and text_ok(row["title"])
              and (row["issue"] is None or is_issue(row["issue"]))
              and isinstance(row["outcome"], str) and row["outcome"] in OUTCOMES + ("imported", PENDING)
              and is_count(row["first"]) and is_count(row["last"])
              and row["first"] <= len(rounds) and row["last"] <= len(rounds)
              and is_severity(row.get("severity")) and is_reason(row.get("reason"))
              and (row.get("refuted") is None or (is_issue(row.get("refuted")) and row["refuted"] <= len(rounds)))
              and (row.get("filed") is None or (is_count(row.get("filed")) and row["filed"] <= len(rounds)))
              and (row.get("key") is None or (isinstance(row.get("key"), str) and KEY_RE.match(row["key"])))
              # an issue and its outcome agree: a row without an issue was skipped or not filed, and has no filed round
              and (row["issue"] is None) == (row["outcome"] in NO_ISSUE)
              and (row["issue"] is not None or row.get("filed") is None)
              # a pending row says since which round it waits, and no other row does
              and (row.get("intent") is None) == (row["outcome"] != PENDING)
              and (row.get("intent") is None
                   or (is_issue(row["intent"]) and row["first"] <= row["intent"] <= len(rounds)))
              and (row.get("titled") is None or (is_issue(row.get("titled")) and row["titled"] <= len(rounds))))
        if not ok:
            raise Fail("a row of the ledger is not readable")
        if row.get("key") is not None:
            # A key names one finding of its report, so of its round: a second row with it is a damaged ledger,
            # and apply could not tell which of the two a finding is (#777).
            if (row["first"], row["key"]) in keyed:
                raise Fail("two rows of one round of the ledger have one key")
            keyed.add((row["first"], row["key"]))
        if row["issue"] is not None and any(r["issue"] == row["issue"] for r in rows):
            raise Fail("two rows of the ledger have one issue")
        seen.add(row["id"])
        out = {k: row[k] for k in ROW_KEYS}
        out.update(severity=row.get("severity"), reason=row.get("reason"), refuted=row.get("refuted"),
                   key=row.get("key"), intent=row.get("intent"), titled=row.get("titled"),
                   # the round its issue was filed in; a row written before this key existed was filed when first seen
                   filed=row["filed"] if "filed" in row else (row["first"] if row["issue"] else None))
        rows.append(out)
    if any(v not in seen for r in rounds for v in r["seen"].values()):
        raise Fail("a round of the ledger names a row that is not in the ledger")
    return rounds, rows


def outside_fences(lines):
    """The lines that are not inside a fenced code block, the fence lines themselves left out."""
    fence = None
    for line in lines:
        m = FENCE_RE.match(line)
        if fence:
            if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= fence[1] and not m.group(2).strip():
                fence = None
            continue
        if m:
            fence = (m.group(1)[0], len(m.group(1)))
            continue
        yield line


def legacy_numbers(comments, repo):
    """Issue numbers that trusted comments without the marker say they filed."""
    found = set()
    for c in comments:
        if not first_line(c["body"]).startswith(LEGACY_HEAD) or not trusted(repo, c):
            continue
        lines = c["body"].lstrip("\ufeff").splitlines()
        if any(x.startswith(MARKER) for x in outside_fences(lines)):
            continue        # a line that begins with the marker: not a comment "without the marker"
        start = next(i for i, x in enumerate(lines) if x.strip())
        fence = None        # (character, length) of the open code block
        for line in lines[start + 1:]:
            m = FENCE_RE.match(line)
            if fence:
                # A block closes on its own character, at least as long, with nothing after it.
                if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= fence[1] and not m.group(2).strip():
                    fence = None
                continue        # an example in a code block files nothing
            if m:
                fence = (m.group(1)[0], len(m.group(1)))
                continue
            if HEAD_RE.match(line):
                break           # the section ends at the next heading
            if INDENTED_RE.match(line):
                continue        # four spaces or a tab: Markdown shows the line as code, so it is an example (#777)
            line = line.strip()
            if line.startswith("- "):
                line = line[2:].lstrip()
            # Only the list of numbers that opens the line: a number in the text after it is a reference.
            m = FILED_RE.match(line)
            if m:
                found.update(int(n) for n in re.findall(r"#([0-9]+)", m.group(1)))
            m = PARKED_RE.match(line)
            if m:
                found.add(int(m.group(1)))
    return sorted(found)


def marked_comments(comments, repo):
    """The comments that are ledgers: the marker opens them and their author can write. Oldest first."""
    return [c for c in comments if first_line(c["body"]).startswith(MARKER) and trusted(repo, c)]


def current(comments, repo):
    """The state of the ledger: (ledger comment or None, rounds, rows, legacy numbers not yet in a row)."""
    marked = marked_comments(comments, repo)
    ledger = marked[-1] if marked else None
    rounds, rows = decode(first_line(ledger["body"])) if ledger else ([], [])
    issues = {r["issue"] for r in rows}
    return ledger, rounds, rows, [n for n in legacy_numbers(comments, repo) if n not in issues]


def cell(title, width=TITLE_WIDTH):
    text = " ".join(title.split())
    text = text if not width or len(text) <= width else text[:width] + "…"
    # A full-width @: "@State" in a title is code, and GitHub (and gh-egress.sh) would read it as a mention.
    # A full-width <: "<!--" in a cell opens an HTML comment on GitHub, and the rest of the table and the audit
    # lines are not shown (#766); a tag would be read as markup. Not an entity: inside a code span `&lt;` is
    # shown as written, and titles that name a tag are usually in one. The JSON on the first line keeps the "<".
    return text.replace("|", "\\|").replace("@", "＠").replace("<", "＜")


def round_cell(n):
    return f"R{n}" if n else "earlier"


def key_marker(issue, row_id):
    return KEY_MARKER.format(issue=issue, row=row_id)


def key_text(issue, row_id):
    """The key as the table and the audit line show it: without the comment signs, which would hide it."""
    return f"key {issue}-{row_id}"


def audit_lines(rounds, rows, issue):
    """The IC_R011 lines of the latest round, derived from the rows so that applying a report twice gives the same text."""
    latest = len(rounds)
    new = [r for r in rows if r["first"] == latest and latest]
    got_issue = [r for r in rows if r["filed"] == latest and latest]     # new rows, and older rows filed this round
    lines = []
    filed = [f"#{r['issue']}" for r in got_issue if r["outcome"] == "filed"]
    if filed:
        lines.append("Filed: " + ", ".join(filed))
    for r in rows:
        if r in new and r["outcome"] == "skipped-a":
            lines.append(f"Skipped: (a) unactionable observation ({r['id']})")
        elif r in new and r["outcome"] == "not-filed":
            lines.append(f"Not filed: {cell(r['title'])} — {cell(r['reason'] or '', 0)}")
        elif r in got_issue and r["outcome"] == "parked-b":
            lines.append(f"Skipped: (b) infeasible — filed as #{r['issue']} with parking-lot label")
        elif r in got_issue and r["outcome"] == "parked-c":
            lines.append(f"Skipped: (c) blocked-on-external — filed as #{r['issue']} with parking-lot label")
    waiting = [r for r in rows if r["outcome"] == PENDING]      # a state, not an event: listed until it is settled
    if waiting:
        lines.append("Pending: " + ", ".join(f"{r['id']} ({key_text(issue, r['id'])})" for r in waiting))
    if not new and not got_issue and not any(r["intent"] == latest for r in waiting):
        lines.append("(none surfaced)")
    refuted = [r["id"] for r in rows if r["refuted"] == latest and latest]
    if refuted:
        lines.append("Judged not valid: " + ", ".join(refuted))
    bypass = BYPASSES[rounds[-1]["bypass"]] if rounds else None
    if bypass:
        lines.append(bypass)
    tracked = [r for r in rows if r["last"] == latest and r["first"] != latest and latest]
    if tracked:
        lines.append("Already tracked: " + ", ".join(
            f"{r['id']} (#{r['issue']})" if r["issue"] else r["id"] for r in tracked))
    return lines


def render(rounds, rows, verified):
    stored = [{k: (dict(sorted(v.items())) if k == "seen" else v) for k, v in r.items()
               if not (k == "bypass" and v is None) and not (k == "seen" and not v)} for r in rounds]
    # filed is written also when it is null: a row that lacks the key is read as filed in its first round
    # The keys are written in one fixed order, whatever order a row was built in: the same rows give the same line.
    order = ROW_KEYS + ("severity", "reason", "refuted", "key", "intent", "titled", "filed")
    kept = [{k: r[k] for k in order if k in ROW_KEYS or k == "filed" or r[k] is not None} for r in rows]
    data = json.dumps({"rounds": stored, "rows": kept}, ensure_ascii=False, separators=(",", ":"))
    # These characters occur only inside JSON strings; written as escapes, no title can end the comment or be
    # taken for a mention by gh-egress.sh.
    for ch in "&<>@":
        data = data.replace(ch, f"\\u{ord(ch):04x}")
    out = [f"{MARKER}{data} -->", HEADING, "", "| ID | Severity | Finding | Issue | First | Last | Note |",
           "|---|---|---|---|---|---|---|"]
    for r in rows:
        issue = f"#{r['issue']}" if r["issue"] else "—"
        note = []
        if r["outcome"] == PENDING:
            note.append("being filed: " + key_text(verified, r["id"]))
        elif not r["issue"] and r["reason"]:
            note.append("not filed: " + cell(r["reason"], 0))      # the whole reason: only a title is cut
        if r["refuted"]:
            note.append(f"judged not valid in R{r['refuted']}")
        out.append(f"| {r['id']} | {r['severity'] or '—'} | {cell(r['title'])} | {issue} | {round_cell(r['first'])} | "
                   f"{round_cell(r['last'])} | {'; '.join(note)} |")
    out += ["", "Rounds: " + " · ".join(f"R{r['r']} = comment {r['report']}" for r in rounds), "",
            f"Latest round (R{len(rounds)}):"] + audit_lines(rounds, rows, verified)
    return "\n".join(out) + "\n"


def decisions(path, rows):
    """The coordinator's decisions, checked key by key. Returns them as one dict."""
    d = load_json(path, "the decisions file")
    if not isinstance(d, dict):
        raise Fail("the decisions are not an object")
    extra = sorted(str(k)[:20] for k in d if k not in DECISION_KEYS)
    if extra:
        raise Fail(f"the decisions hold the key {extra[0]!r}; the keys are {', '.join(sorted(DECISION_KEYS))}")
    if not isinstance(d.get("matched"), list) or not isinstance(d.get("new"), list):
        raise Fail("the decisions must hold the lists matched and new")
    if not isinstance(d.get("refuted", []), list) or not isinstance(d.get("filed", []), list) \
            or not isinstance(d.get("retitle", {}), dict) or not isinstance(d.get("legacy", []), list):
        raise Fail("refuted, filed and legacy must be lists, and retitle an object")
    if not isinstance(d.get("pending", []), list) or not isinstance(d.get("not_filed", {}), dict) \
            or not isinstance(d.get("keys", {}), dict):
        raise Fail("pending must be a list, and not_filed and keys objects")
    if not all(is_issue(n) for n in d.get("legacy", [])):
        raise Fail("legacy must list issue numbers")
    if not is_bypass(d.get("bypass")):
        raise Fail("the decisions name a bypass other than env-skip and unattended-skip")
    by_id = {r["id"]: r for r in rows}
    for name in ("matched", "refuted", "pending"):
        for rid in d.get(name, []):
            if not isinstance(rid, str) or rid not in by_id:
                raise Fail(f"{name} names {str(rid)[:20]!r}, which is not a row of the ledger")
    both = sorted(set(d["matched"]) & set(d.get("refuted", [])))
    if both:
        raise Fail(f"{both[0]} is both matched and refuted; a finding is one or the other in a round")
    both = sorted(set(d.get("pending", [])) & set(d.get("refuted", [])))
    if both:
        raise Fail(f"{both[0]} is both pending and refuted; a finding is one or the other in a round")
    filed = []
    for item in d.get("filed", []):
        if not isinstance(item, dict) or not isinstance(item.get("id"), str) or item["id"] not in by_id \
                or not is_issue(item.get("issue")):
            raise Fail("an entry of filed must name a row of the ledger and the issue it was filed as")
        if any(f["id"] == item["id"] or f["issue"] == item["issue"] for f in filed):
            raise Fail("filed names one row or one issue twice")
        if item["id"] in d.get("refuted", []):
            raise Fail(f"{item['id']} is both refuted and filed; a finding is one or the other in a round")
        outcome = item.get("outcome", "filed")
        if outcome not in ("filed", "parked-b", "parked-c"):
            raise Fail("an entry of filed has an outcome other than filed, parked-b and parked-c")
        row = by_id[item["id"]]
        if row["issue"] is not None and row["issue"] != item["issue"]:
            raise Fail(f"{row['id']} already has issue #{row['issue']}; the issue of a row is not changed")
        if any(r["issue"] == item["issue"] and r is not row for r in rows):
            raise Fail(f"issue #{item['issue']} is already the issue of another row")
        filed.append({"id": item["id"], "issue": item["issue"], "outcome": outcome})
    retitle = {}
    for rid, change in d.get("retitle", {}).items():
        change = {"title": change} if isinstance(change, str) else change
        if rid not in by_id or not isinstance(change, dict) or not change or set(change) - {"title", "reason"}:
            raise Fail("retitle must map a row of the ledger to a title, or to an object with title and reason")
        title, reason = change.get("title"), change.get("reason")
        if "title" in change and (not isinstance(title, str) or not title.strip() or not text_ok(title)):
            raise Fail("retitle must give a title that is not empty")
        if "reason" in change and (reason is None or not is_reason(reason)):
            raise Fail(f"retitle must give a reason of one line of at most {REASON_WIDTH} characters")
        if "reason" in change and any(f["id"] == rid for f in filed):
            raise Fail(f"{rid} gets an issue in filed and a reason in retitle; a row with an issue has no reason")
        retitle[rid] = {k: v.strip() for k, v in change.items()}
    not_filed = {}
    for rid, reason in d.get("not_filed", {}).items():
        if rid not in by_id or reason is None or not is_reason(reason):
            raise Fail(f"not_filed must map a row of the ledger to a reason of one line of at most {REASON_WIDTH} characters")
        if any(f["id"] == rid for f in filed):
            raise Fail(f"{rid} is in both filed and not_filed; its issue was filed or it was not")
        not_filed[rid] = reason.strip()
    keys = {}
    for key, target in d.get("keys", {}).items():
        if not KEY_RE.match(key) or not ((isinstance(target, str) and target in by_id) or is_issue(target)):
            raise Fail("keys must map the key of a finding to the row, or to the issue of legacy, it was matched to")
        keys[key] = target
    new = []
    for item in d["new"]:
        if not isinstance(item, dict) or not isinstance(item.get("title"), str) or not item["title"].strip():
            raise Fail("a new finding has no title")
        if not text_ok(item["title"]):
            raise Fail("a new finding has a title that cannot be written as UTF-8")
        outcome, issue, severity, reason = item.get("outcome"), item.get("issue"), item.get("severity"), item.get("reason")
        key = item.get("key")
        if not isinstance(key, str) or not KEY_RE.match(key):
            raise Fail("a new finding must carry a key: its number in the report, 1 to 40 letters, digits, . _ or -")
        if any(n["key"] == key for n in new):
            raise Fail(f"two entries of new have the key {key!r}; a key names one finding of the report")
        if not isinstance(outcome, str) or outcome not in OUTCOMES + (PENDING,):
            raise Fail(f"a new finding has the outcome {str(outcome)[:20]!r}; it must be one of "
                       f"{', '.join(OUTCOMES + (PENDING,))}")
        if key in keys:
            raise Fail(f"the key {key!r} is in both new and keys; a finding is new or it matched a row")
        if outcome in NO_ISSUE and issue is not None:
            raise Fail(f"a finding with the outcome {outcome} was not filed, so it cannot name an issue")
        if outcome not in NO_ISSUE and not is_issue(issue):
            raise Fail(f"a finding with the outcome {outcome} must name the issue it was filed as")
        if severity is None or not is_severity(severity):
            raise Fail("a new finding must carry its severity (letters, digits and -, at most 12 characters)")
        if not is_reason(reason) or (outcome in ("skipped-a", "not-filed") and reason is None):
            raise Fail(f"a finding that was not filed must say why in reason (one line, at most {REASON_WIDTH} characters)")
        if outcome == PENDING and reason is not None:
            raise Fail("a pending finding has no reason yet: it is about to be filed")
        new.append({"key": key, "title": item["title"].strip(), "issue": issue, "outcome": outcome, "severity": severity,
                    "reason": reason.strip() if reason else None})
    numbers = [item["issue"] for item in new if item["issue"] is not None]
    if len(numbers) != len(set(numbers)):
        raise Fail("two entries of new name one issue; each finding is its own issue")
    taken = {f["issue"] for f in filed}
    if any(item["issue"] in taken for item in new):
        raise Fail("one issue is named in both filed and new; it belongs to the row filed names")
    refuted_issues = {by_id[rid]["issue"] for rid in d.get("refuted", [])} - {None}
    if any(item["issue"] in refuted_issues for item in new):
        raise Fail("new names the issue of a row that refuted also names; a finding is one or the other in a round")
    return {"matched": d["matched"], "refuted": d.get("refuted", []), "filed": filed, "legacy": sorted(set(d.get("legacy", []))), "retitle": retitle, "new": new,
            "bypass": d.get("bypass"), "pending": d.get("pending", []), "not_filed": not_filed, "keys": keys}


def cmd_read(opts):
    comments = load_comments(opts)      # unreadable: main prints legacy null, which is not "no issue was filed"
    repo = opts["--repo"]
    try:
        marked = marked_comments(comments, repo)
    except Unknown as exc:
        # Not "no ledger": the rows of a comment that may be the ledger are not read, and nothing may be filed.
        return {"comment_id": None, "author": None, "editable": None, "writer": None, "status": "error",
                "rounds": [], "rows": [], "legacy": None, "reason": str(exc)}, 3
    head = {"comment_id": marked[-1]["id"], "author": marked[-1]["login"]} if marked \
        else {"comment_id": None, "author": None}
    # The account decides one thing, whether the ledger is rewritten in place. The rows and legacy do not
    # need it: without it they are still returned, and editable is null (verify round 2 of #753).
    try:
        me, note = session(opts), ""
    except Fail as exc:
        me, note = None, f"editable is unknown: {exc}"
    head["editable"] = (marked[-1]["login"] == me if marked else False) if me is not None else None
    # Whether this account may file follow-up issues and post the ledger at all (#771). Unknown is null, and
    # Step 5b treats everything but true as no.
    try:
        head["writer"] = writes(repo, me) if me is not None else None
    except Unknown:
        head["writer"] = None
    try:
        ledger, rounds, rows, legacy = current(comments, repo)
    except Unknown as exc:
        return dict(head, status="error", rounds=[], rows=[], legacy=None, reason=str(exc)), 3
    except Exception as exc:
        # The rows cannot be read, the unmarked comments may be: the coordinator still matches against the
        # issues they filed, so a damaged ledger does not make every round file them again.
        reason = str(exc) if isinstance(exc, Fail) else f"the ledger could not be read ({exc.__class__.__name__})"
        try:
            legacy = legacy_numbers(comments, repo)
        except Exception:
            legacy = None
        return dict(head, status="error", rounds=[], rows=[], legacy=legacy, reason=reason), 3
    return dict(head, status="found" if ledger else "none", rounds=rounds, rows=rows, legacy=legacy, reason=note), 0


def not_taken(item, row, number, named):
    """What to say about an entry of `new` whose row was recorded before, or "" (#895).

    Such an entry changes nothing in the row but the round it was last seen. That is right for a report that is applied
    again: the entry is written as it was the first time (pending, or not filed), and the row has moved on since. It is a
    mistake when the entry gives a result that the row did not get: the caller wrote it here in place of `filed`,
    `not_filed` or `pending`, and would take the "ok" for a yes. `named`: the rows other keys of these decisions gave a result."""
    if row["issue"] is None and row["outcome"] != PENDING and item["issue"] is None:
        # a row that is not filed. An entry that says pending is as it was written when the filing was refused since; a
        # skipped row was never pending in this report. A later round, or retitle, may have changed what the entry gave.
        if number < row["last"] or row["id"] in named:
            return ""
        if item["outcome"] == PENDING:
            if row["outcome"] != "skipped-a":
                return ""
            do = f"put {json.dumps(row['id'])} into pending"
        elif item["outcome"] != row["outcome"] or (item["reason"] != row["reason"] and row["titled"] is None):
            do = f"it keeps the outcome {row['outcome']} and its reason (retitle changes a reason)"
        else:
            return ""
    elif item["issue"] is None:
        # not filed: only a row that still waits lacks this, and not one a later round has recorded since
        if item["outcome"] == PENDING or row["outcome"] != PENDING or number < row["intent"] or row["id"] in named:
            return ""
        do = f"put {json.dumps({row['id']: item['reason']}, ensure_ascii=False)} into not_filed"
    elif row["issue"] is not None:
        if (item["issue"], item["outcome"]) == (row["issue"], row["outcome"]):
            return ""
        do = f"it keeps issue #{row['issue']} with the outcome {row['outcome']}"
    else:
        entry = {"id": row["id"], "issue": item["issue"]}
        if item["outcome"] != "filed":
            entry["outcome"] = item["outcome"]
        do = f"put {json.dumps(entry)} into filed, and write its entry of new as it was"    # one issue in both is refused
    return f"{row['id']} is recorded already, so new changes nothing in it: {do}"


def cmd_apply(opts):
    comments = load_comments(opts)
    me = session(opts)      # apply needs the account: it decides between create and edit
    if not writes(opts["--repo"], me):
        # A ledger by an account that cannot write is not read back by the next round (#771).
        raise Fail(f"{me} has no write access to {opts['--repo']}: a ledger it posted would not be read back")
    ledger, rounds, rows, legacy = current(comments, opts["--repo"])
    dec = decisions(opts["--decisions"], rows)
    bypass = dec["bypass"]
    titles = load_json(opts["--titles"], "the titles file") if "--titles" in opts else {}
    if not isinstance(titles, dict):
        raise Fail("the titles file is not an object")
    report = int(opts["--report-id"])
    number = next((r["r"] for r in rounds if r["report"] == report), None)
    if number is None:
        number = len(rounds) + 1
        rounds.append({"r": number, "report": report, "bypass": bypass, "seen": {}})
    elif bypass is not None:
        rounds[number - 1]["bypass"] = bypass
    next_id = max([int(ROW_ID_RE.match(r["id"]).group(1)) for r in rows] or [0]) + 1
    for value in titles.values():
        if not isinstance(value, str) or not text_ok(value):
            raise Fail("a title of the titles file is not text that can be written as UTF-8")
    claimed = {f["issue"] for f in dec["filed"]}      # an issue of legacy that filed gives to a row is that row's
    back = [n for n in legacy if n in claimed]
    legacy = [n for n in legacy if n not in claimed]
    for n in legacy:
        title = titles.get(str(n), "").strip()
        rows.append({"id": f"F{next_id}", "issue": n, "title": title, "first": 0, "last": 0, "outcome": "imported",
                     "severity": None, "reason": None, "refuted": None, "filed": 0, "key": None, "intent": None,
                     "titled": None})
        next_id += 1
    by_id = {r["id"]: r for r in rows}
    by_issue = {r["issue"]: r for r in rows if r["issue"]}

    def seen_again(row):
        # The last round never moves back: an earlier report applied again leaves a later round in place.
        row["last"] = max(row["last"], number)
        if row["refuted"] is not None and row["refuted"] <= number:
            row["refuted"] = None

    for rid, change in dec["retitle"].items():
        row = by_id[rid]
        # Not when a later round has retitled the row since: an earlier report applied again would put the
        # older title, or the older reason, back (#777).
        if number >= (row["titled"] or 0):
            row.update(change, titled=number)
    for rid in dec["matched"]:
        seen_again(by_id[rid])
    for rid in dec["refuted"]:
        row = by_id[rid]
        # a later round that saw it again, or judged it again, stands
        if row["last"] <= number and (row["refuted"] is None or row["refuted"] <= number):
            row["refuted"] = number
    for rid in dec["pending"]:
        row = by_id[rid]
        # Recorded as about to be filed. Not when a later round has dealt with the row since: an earlier report
        # applied again leaves what the later round wrote.
        if row["issue"] is None and row["outcome"] != PENDING and number >= row["last"]:
            row.update(outcome=PENDING, reason=None, intent=number)
        seen_again(row)
    for item in dec["filed"]:
        row = by_id[item["id"]]
        if by_issue.get(item["issue"], row) is not row:      # a row imported in this run already has that issue
            raise Fail(f"issue #{item['issue']} is already the issue of another row")
        if number < row["first"]:
            raise Fail(f"{row['id']} was first seen in round {row['first']}; round {number} cannot have filed it")
        if row["issue"] is None:
            # filed in this round; in the round that recorded the row, when a later round found its issue by the
            # key; or in an earlier one that left only an unmarked comment (shown as earlier)
            when = row["intent"] if row["outcome"] == PENDING else (0 if item["issue"] in back else number)
            row.update(issue=item["issue"], outcome=item["outcome"], reason=None, filed=when, intent=None)
            by_issue[row["issue"]] = row
        seen_again(row)
    for n in dec["legacy"]:
        if n not in by_issue:
            raise Fail(f"legacy names #{n}, which no row and no unmarked comment holds")
        seen_again(by_issue[n])
    for rid, reason in dec["not_filed"].items():
        row = by_id[rid]
        # Only a row that waits, and not for a round before the one that recorded it.
        if row["outcome"] == PENDING and number >= row["intent"]:
            row.update(outcome="not-filed", reason=reason, intent=None)
            seen_again(row)
    # Which row each finding of this report was matched to, so that the report applied again from the start
    # finds the same rows without a second judgement (a title may have changed since).
    seen_rows = rounds[number - 1]["seen"]
    for key, target in dec["keys"].items():
        row = by_id.get(target) if isinstance(target, str) else by_issue.get(target)
        if row is None:
            raise Fail(f"keys names #{target}, which no row and no unmarked comment holds")
        if any(r["first"] == number and r["key"] == key for r in rows):
            raise Fail(f"the key {key!r} is the key of a row this report added; it cannot also have matched a row")
        if seen_rows.get(key, row["id"]) != row["id"]:
            raise Fail(f"the finding {key!r} of this report was matched to {seen_rows[key]} before; it cannot move to {row['id']}")
        seen_rows[key] = row["id"]
    assigned, ignored = [], []
    named = set(dec["pending"]) | set(dec["not_filed"])
    by_key = {r["key"]: r for r in rows if r["first"] == number and r["key"]}
    for item in dec["new"]:
        # The row an earlier run of this report wrote for this finding: same round, same key. The title, the
        # issue and the outcome of that row may have changed since; the key does not.
        row = by_key.get(item["key"])
        if row is not None:
            if row["id"] in dec["refuted"]:
                raise Fail(f"{row['id']} is refuted and also found again through new; it is one or the other")
            seen_again(row)
            ignored.append(not_taken(item, row, number, named))
            continue
        if item["key"] in seen_rows:
            raise Fail(f"the finding {item['key']!r} of this report was matched to {seen_rows[item['key']]} before; it cannot also be new")
        if item["issue"] in by_issue:
            raise Fail(f"#{item['issue']} is already the issue of {by_issue[item['issue']]['id']}; "
                       "a finding that matches a row goes into matched, and one that matches legacy into legacy")
        row = {"id": f"F{next_id}", "issue": item["issue"], "title": item["title"], "first": number, "last": number,
               "outcome": item["outcome"], "severity": item["severity"], "reason": item["reason"], "refuted": None,
               "filed": number if item["issue"] else None, "key": item["key"],
               "intent": number if item["outcome"] == PENDING else None, "titled": None}
        next_id += 1
        rows.append(row)
        by_key[row["key"]] = row
        if row["issue"]:
            by_issue[row["issue"]] = row
        assigned.append({"id": row["id"], "issue": row["issue"]})
    body = render(rounds, rows, opts["--issue"])
    if len(body) > LIMIT:
        raise Fail(f"the ledger would be {len(body)} characters, over the {LIMIT}-character limit of this helper")
    try:
        encoded = body.encode("utf-8")      # before the file is opened: a failure here must leave no file
    except UnicodeEncodeError:
        raise Fail("the ledger holds text that cannot be written as UTF-8")
    try:
        with open(opts["--out"], "wb") as fh:
            fh.write(encoded)
    except OSError as exc:
        raise Fail(f"could not write the output file: {exc.strerror or exc}")
    edit = ledger is not None and ledger["login"] == me
    ignored = [said for said in ignored if said]
    return {"status": "ok", "action": "edit" if edit else "create", "comment_id": ledger["id"] if edit else None,
            "round": number, "assigned": assigned, "imported": legacy,
            "pending": [{"id": r["id"], "marker": key_marker(opts["--issue"], r["id"])} for r in rows if r["outcome"] == PENDING],
            "reason": "not taken from new: " + "; ".join(ignored) if ignored else ""}, 0


def current_name(repo):
    """The name the repository has on GitHub now (scripts/repo-current.py), or (None, why). A search under a name it no longer has answers
    with nothing and no error (#683), which would read as "no issue carries the key"."""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "repo-current.py")
    try:
        spec = importlib.util.spec_from_file_location("idd_repo_current", path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        name, line = module.current(repo)
    except Exception as exc:
        return None, f"the current name of {repo} could not be read ({exc.__class__.__name__})"
    if line and line.startswith("⚠"):
        return None, f"the current name of {repo} could not be read, so a search under it proves nothing"
    return name, ""


def find_key(name, repo, issue, row_id):
    """(found, issue numbers, reason) for the issues of the repository whose body holds the marker of a row.

    found is one of: one · none · many · unknown. The search matches words, not the line, so every hit is checked
    against the body it returned: one line of it must be the marker and nothing else. A pull request, the verified
    issue itself and an issue by an account that cannot write (the same two steps as for a ledger) do not count.
    An answer that may not hold every hit is unknown."""
    marker = key_marker(issue, row_id)
    query = urllib.parse.quote(f'repo:{name} is:issue in:body "{KEY_PHRASE.format(issue=issue, row=row_id)}"', safe="")
    try:
        data = gh_json(["api", f"search/issues?q={query}&per_page={SEARCH_PAGE}"], "the issues that carry a follow-up key")
    except Stop as exc:
        return "unknown", [], str(exc)
    items = data.get("items") if isinstance(data, dict) else None
    if not isinstance(items, list) or data.get("incomplete_results") is not False or data.get("total_count") != len(items):
        return "unknown", [], "the search did not return every hit (incomplete, or more than one page)"
    hits = []
    for item in items:
        if not isinstance(item, dict) or not is_issue(item.get("number")) or not isinstance(item.get("body") or "", str):
            return "unknown", [], "the search returned an issue that cannot be read"
        if "pull_request" in item or item["number"] == int(issue):
            continue
        if marker not in [line.strip() for line in (item.get("body") or "").splitlines()]:
            continue
        user = item.get("user") if isinstance(item.get("user"), dict) else {}
        author = {"assoc": item.get("author_association"), "login": user.get("login") or ""}
        try:
            if not trusted(repo, author):
                continue
        except Unknown as exc:
            return "unknown", [], str(exc)
        hits.append(item["number"])
    hits = sorted(set(hits))
    return ("none", "one")[len(hits)] if len(hits) < 2 else "many", hits, ""


def cmd_pending(opts):
    comments = load_comments(opts)
    repo, issue = opts["--repo"], opts["--issue"]
    ledger, rounds, rows, legacy = current(comments, repo)
    waiting = [r for r in rows if r["outcome"] == PENDING]
    if not waiting:
        return {"status": "ok", "rows": [], "reason": ""}, 0      # nothing to look up: GitHub is not asked
    name, why = current_name(repo)
    out = []
    for row in waiting:
        found, issues, reason = ("unknown", [], why) if name is None else find_key(name, repo, issue, row["id"])
        out.append({"id": row["id"], "marker": key_marker(issue, row["id"]), "found": found, "issues": issues,
                    "reason": reason})
    return {"status": "ok", "rows": out, "reason": ""}, 0


def main(argv):
    try:
        command, opts = parse(argv)
    except Usage as exc:
        print(f"followup-ledger: {exc}", file=sys.stderr)
        return 64
    try:
        result, code = {"read": cmd_read, "apply": cmd_apply, "pending": cmd_pending}[command](opts)
    except Exception as exc:
        # Whatever went wrong, the caller gets one JSON line and exit 3: Step 5b reads the reason from it.
        reason = str(exc) if isinstance(exc, Fail) else f"followup-ledger failed ({exc.__class__.__name__})"
        result, code = {"status": "error", "reason": reason}, 3
        if command == "read":
            result["legacy"] = None
    # ASCII only: the one line of JSON must print whatever the encoding of the terminal is.
    print(json.dumps(result, ensure_ascii=True))
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

#!/usr/bin/env python3
"""routing-record.py — hand one record of a verify round to `idd-route record` (idd-verify Step 5d, #434).

    routing-record.py --dir=<the round's directory> --issue=<N> --repo=<owner/repo> --stats-file=<path>
                      --agent=<who implemented what this round reviewed> [--signals=<word,word>] [--report=<file>]

Every value of the record has one source. The two the program cannot know arrive as arguments; the rest it reads:

  agent         --agent, given by the session that runs the round. Put in lower case, and a version written as two
                single digits with a hyphen takes a dot (`claude-opus-5-5` → `claude-opus-5.5`), the form
                idd-route groups by version family. Letters, digits, `.` and `-` only, starting with a letter or a digit.
  signals       --signals, words of plugins/idd-route/references/signal-vocabulary.md chosen by the session, comma
                separated; each is lower-case letters, digits and `_`. Empty: the flag is left out.
  complexity    the `### Complexity` of the latest trusted Diagnosis comment (scripts/lib/diagnosis.py; GitHub says
                whether a member can write, #1029), read by idd_parse_complexity (scripts/lib/actionability.sh). One of
                Simple, Plan, Spectra.
  scope         <dir>/diff.patch, the diff the reviewers read: its `diff --git` lines, and the added and removed
                lines inside its hunks.
  round trips   the comments on the issue that open with `## Verify: … #N` (a report) or `## Verify (…`
                (the pointer a PR-mode or cluster round leaves on the issue, `## Verify (via PR #50)`), written
                by an author whose association is that of a writer (OWNER, MEMBER, COLLABORATOR) or by the account
                running the pipeline. The report of this round is posted before this step, so it is one of them.
  findings      the tables of the report (<dir>/master.md) whose last header cell is `Action`, as GitHub renders
                them (`gh api markdown`, read with scripts/lib/rendered.py, the reader verify-gate.py uses):
                  blocking   rows whose Action is `Blocking`, whatever their Severity
                  medium     rows of `In-scope fix`, `Follow-up` or `Needs decision` at MEDIUM or P2, and those at
                             CRITICAL, HIGH, P0 or P1 (idd-route has no higher field for a finding that does not block)
                  low        rows of those three Actions at LOW, P3 or INFO
                  followups  rows whose Action is `Follow-up`
                A `Rejected` row is in no count. A cell with several severity words takes the most severe.
  recorded-by   `idd-verify-<version>` from this plugin's plugin.json.

When any of them cannot be read, nothing is written: one line on stderr begins `routing outcome not recorded:` and
gives the reason. idd-route's own output is not hidden.

Exit  0 the record was handed to idd-route and it exited 0 · 3 nothing was recorded · 64 usage.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import diagnosis  # noqa: E402
import ghread  # noqa: E402
import rendered  # noqa: E402

TIERS = ("Simple", "Plan", "Spectra")
ACTIONS = ("Blocking", "In-scope fix", "Follow-up", "Rejected", "Needs decision")
SEVERITY_RANK = ["CRITICAL", "P0", "HIGH", "P1", "MEDIUM", "P2", "LOW", "P3", "INFO"]   # most severe first
LOW = ("LOW", "P3", "INFO")
AGENT_RE = re.compile(r"^[a-z0-9][a-z0-9.-]*$")
SIGNAL_RE = re.compile(r"^[a-z][a-z0-9_]*$")
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
HTML_COMMENT_LINE_RE = re.compile(r"^\s*<!--.*-->\s*$")


class NotRecorded(Exception):
    pass


def shown(value):
    """A value for a message: one line, at most 60 characters."""
    return " ".join(str(value).split())[:60]


def agent_name(raw):
    name = raw.strip().lower()
    if not name:
        raise NotRecorded("no agent was given (the session that runs the round names who implemented the change)")
    name = re.sub(r"(?<![0-9])([0-9])-([0-9])(?![0-9])", r"\1.\2", name)
    if not AGENT_RE.match(name):
        raise NotRecorded(f"the agent '{shown(raw)}' is not a name of letters, digits, '.' and '-'")
    return name


def signal_words(raw):
    if not raw.strip():
        return ""
    words = raw.strip().split(",")
    if not all(SIGNAL_RE.match(w) for w in words):
        raise NotRecorded(f"the signals '{shown(raw)}' are not comma-separated words of lower-case letters, digits and '_'")
    return ",".join(words)


def scope(path):
    """(files, changed lines) of the diff."""
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            lines = fh.read().splitlines()
    except OSError as exc:
        raise NotRecorded(f"diff.patch of the round could not be read ({exc.__class__.__name__})")
    files = loc = 0
    in_hunk = False
    for line in lines:
        if line.startswith("diff --git "):
            files, in_hunk = files + 1, False
        elif line.startswith("@@"):
            in_hunk = True
        elif in_hunk and line[:1] in ("+", "-"):
            loc += 1
    if not files:
        raise NotRecorded("diff.patch names no file")
    return files, loc


def gh(*args):
    try:
        ran = subprocess.run(["gh", *args], capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=120)
    except (OSError, subprocess.SubprocessError):
        return None
    return ran.stdout if ran.returncode == 0 else None


def comments_of(repo, issue):
    out = gh("api", f"repos/{repo}/issues/{issue}/comments", "--paginate",
             "--jq", "[.[] | {body, author_association, login: .user.login}]")
    got, at, dec = [], 0, json.JSONDecoder()
    try:
        if out is None:
            raise ValueError
        while True:   # one JSON array a page
            while at < len(out) and out[at].isspace():
                at += 1
            if at >= len(out):
                return got
            page, at = dec.raw_decode(out, at)
            if not isinstance(page, list) or not all(isinstance(c, dict) for c in page):
                raise ValueError
            got += page
    except ValueError:
        raise NotRecorded(f"the comments of #{issue} could not be read")


class Operator:
    """The login of the account running the pipeline, asked once and only when a comment has to be
    judged whose author's association does not settle it. A lookup that fails records nothing: judging such a comment untrusted could drop the
    round's own report (posted by the running account) and record a count one round short."""

    def __init__(self):
        self.login = None

    def __call__(self):
        if self.login is None:
            self.login = (gh("api", "user", "--jq", ".login") or "").strip()
            if not self.login:
                raise NotRecorded("the login of the account running the round could not be read, so a comment by an "
                                  "author who cannot write could not be judged")
        return self.login


def trusted(comment, operator):
    """The author's association is that of a writer, or it is the account running the pipeline. Only for the reports that
    are counted: whose Diagnosis counts is asked in complexity()."""
    if diagnosis.association(comment) in diagnosis.TRUSTED:
        return True
    who, me = diagnosis.login(comment), operator()
    return bool(who and me and who.lower() == me.lower())


def complexity(comments, operator, repo):
    try:
        body, _ = diagnosis.latest(comments, operator, ghread.writes_in(repo))
    except ghread.Stop as exc:
        raise NotRecorded(f"whether the author of a Diagnosis can write could not be read ({shown(ghread.why_unread(exc))})")
    if not body:
        raise NotRecorded("the issue has no trusted Diagnosis comment to read the Complexity from")
    with tempfile.NamedTemporaryFile("w", suffix=".md", encoding="utf-8") as fh:
        fh.write(body)
        fh.flush()
        try:
            ran = subprocess.run(["bash", "-c", '. "$1" || exit 90; idd_parse_complexity "$(cat "$2")"', "routing-record",
                                  os.path.join(HERE, "lib", "actionability.sh"), fh.name],
                                 capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=60)
        except (OSError, subprocess.SubprocessError) as exc:
            raise NotRecorded(f"the Complexity of the Diagnosis could not be read ({exc.__class__.__name__})")
    tier = ran.stdout.strip()
    if ran.returncode != 0 or tier not in TIERS:
        why = shown(ran.stderr) or (f"'{shown(tier)}'" if tier else f"exit {ran.returncode}")
        raise NotRecorded(f"the Complexity of the latest Diagnosis is not Simple, Plan or Spectra ({why})")
    return tier


def opening_line(body):
    for line in (body or "").splitlines():
        if line.strip() and not HTML_COMMENT_LINE_RE.match(line):
            return line
    return ""


def round_trips(comments, issue, operator):
    own = re.compile(rf"^## Verify(?:: .*#{issue}(?![0-9])| \()")
    n = sum(1 for c in comments if own.match(opening_line(c.get("body"))) and trusted(c, operator))
    if not n:
        raise NotRecorded(f"no verify report or pointer by an author who can write is on #{issue}, so the round trips "
                          "cannot be counted")
    return n


def findings(report, repo):
    """{blocking, medium, low, followups} of the report's findings tables, as GitHub draws them."""
    if not os.path.isfile(report):
        raise NotRecorded(f"the report {os.path.basename(report)} of the round could not be read")
    html = gh("api", "--method", "POST", "markdown", "-F", f"text=@{report}", "-f", "mode=gfm", "-f", f"context={repo}")
    if html is None or not html.strip():
        raise NotRecorded("GitHub did not render the report, so its findings were not counted")
    try:
        root = rendered.parse(html)
    except ValueError:
        raise NotRecorded("the rendered report could not be read")
    n = {"blocking": 0, "medium": 0, "low": 0, "followups": 0}
    for table in rendered.tables([root]):
        rows = rendered.table_rows(table)
        head = rows[0][1] if rows and rows[0][0] else []
        if not head or head[-1] != "Action":
            continue
        if "Severity" not in head:
            raise NotRecorded("a findings table has no Severity column")
        sev = head.index("Severity")
        for _, cells in rows[1:]:
            if len(cells) != len(head):
                raise NotRecorded(f"a findings row has {len(cells)} cells and its header has {len(head)}")
            action = cells[-1]
            if action not in ACTIONS:
                raise NotRecorded(f"the Action '{shown(action)}' of a findings row is not one of {', '.join(ACTIONS)}")
            if action == "Blocking":
                n["blocking"] += 1
                continue
            if action == "Rejected":
                continue
            if action == "Follow-up":
                n["followups"] += 1
            words = re.findall(r"\b(CRITICAL|HIGH|MEDIUM|LOW|INFO|P[0-3])\b", cells[sev].upper())
            if not words:
                raise NotRecorded(f"the Severity '{shown(cells[sev])}' of a {action} row does not read")
            n["low" if min(words, key=SEVERITY_RANK.index) in LOW else "medium"] += 1
    return n


def plugin_version():
    try:
        with open(os.path.join(HERE, "..", ".claude-plugin", "plugin.json"), encoding="utf-8") as fh:
            version = json.load(fh).get("version")
    except (OSError, ValueError, AttributeError):
        version = None
    if not isinstance(version, str) or not re.match(r"^[0-9]+\.[0-9]+\.[0-9]+[0-9A-Za-z.+-]*$", version):
        raise NotRecorded("the plugin's version could not be read from plugin.json")
    return version


def record(a):
    agent = agent_name(a.agent)
    signals = signal_words(a.signals)
    if not re.match(r"^[0-9]+$", a.issue):
        raise NotRecorded(f"the issue '{shown(a.issue)}' is not a number")
    if not REPO_RE.match(a.repo):
        raise NotRecorded(f"the repository '{shown(a.repo)}' is not owner/repo")
    if not a.stats_file:
        raise NotRecorded("no stats file was given")
    if not a.dir or not os.path.isdir(a.dir):
        raise NotRecorded("the round's directory is not there")
    files, loc = scope(os.path.join(a.dir, "diff.patch"))
    report = a.report or os.path.join(a.dir, "master.md")
    if not os.path.isfile(report):
        raise NotRecorded(f"the report {os.path.basename(report)} of the round could not be read")
    comments = comments_of(a.repo, a.issue)
    operator = Operator()
    tier = complexity(comments, operator, a.repo)
    trips = round_trips(comments, a.issue, operator)
    n = findings(report, a.repo)
    cmd = ["idd-route", "record", "--stats-file", a.stats_file, "--issue", a.issue, "--issue-repo", a.repo,
           "--agent", agent, "--complexity", tier, "--scope-files", str(files), "--scope-loc", str(loc)]
    if signals:
        cmd += ["--signals", signals]
    cmd += ["--round-trips", str(trips), "--verify-blocking", str(n["blocking"]), "--verify-medium", str(n["medium"]),
            "--verify-low", str(n["low"]), "--followups", str(n["followups"]), "--outcome", "in_review",
            "--recorded-by", f"idd-verify-{plugin_version()}"]
    sys.stdout.flush()
    try:
        code = subprocess.run(cmd, stdin=subprocess.DEVNULL, timeout=120).returncode   # its output is not hidden
    except (OSError, subprocess.SubprocessError) as exc:
        raise NotRecorded(f"idd-route record could not be run ({exc.__class__.__name__})")
    if code != 0:
        raise NotRecorded(f"idd-route record exited {code}")
    print(f"routing outcome recorded: #{a.issue} agent {agent}, {tier}, round trip {trips}, {files} file(s) and {loc} "
          f"line(s), {n['blocking']} blocking, {n['medium']} medium, {n['low']} low, {n['followups']} follow-up")


class Parser(argparse.ArgumentParser):
    def error(self, message):
        print(f"routing-record: {message}\n{self.format_usage()}", file=sys.stderr, end="")
        sys.exit(64)


def main(argv):
    p = Parser(prog="routing-record.py", allow_abbrev=False, add_help=False)
    for flag in ("--dir", "--issue", "--repo", "--stats-file", "--agent"):
        p.add_argument(flag, required=True)
    p.add_argument("--signals", default="")
    p.add_argument("--report", default="")
    a = p.parse_args(argv)
    try:
        record(a)
    except NotRecorded as why:
        print(f"routing outcome not recorded: {why}", file=sys.stderr)
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

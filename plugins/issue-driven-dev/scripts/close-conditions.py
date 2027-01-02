#!/usr/bin/env python3
"""close-conditions.py — may /idd-close close this issue without asking anybody? (#918)

usage:
  close-conditions.py --repo R --issue N --cwd DIR --summary FILE|none [--scrub-level L] [--only gates]

R: the repository the issue lives in. DIR: the clone. FILE: the closing summary as it will be posted; `none` before it is
written, and then item 12 says that the text was not checked yet. L: the privacy level it is posted at (enforce, the
default, warn or light). `--only gates` looks at items 3, 6 and 8 alone, the gates that refuse whoever asks: for a close a
person said to go on with. It never says that the other nine hold.

The twelve items are a closed list; nothing is added or left out because it is alike. What cannot be read does not hold.

   1  the issue is open, the newest trusted Diagnosis has a type that reads and is not `meeting`, and the labels and the
      body do not say meeting against it (the `⚠` lines of idd-close)
   2  at least one pull request that declares the issue is merged into the default branch, and the merge is one of
      MERGES: today, one made by the account of a person
   3  the checklist gate of Step 0 passes, and the newest Strategy and plan name no further pull request or part that the
      merges of item 2 may not cover (parts_left). A person's text replaces an older list only when the person can write to
      the repository; anybody else's can only add open items
   4  a commit of the default branch references the issue, and the history is whole
   5  the attachments are as the manifest has them; in a cloud session an issue with attachments needs a manifest there
   6  the open pull requests were read whole and none references the issue
   7  what every merged pull request that names the issue brought is on the default branch, no merge of item 2 was reverted
      there, and no branch `idd/N` or `idd/N-*`, here or on origin, has commits that did not land
   8  the spec archive gate says `pass`
   9  the semantic gate of Step 1.6 ran and has no warning
  10  the newest trusted verify report, on the issue or on its pull requests, is PASS without a Blocking finding, and it
      reviewed the head of the newest merge of item 2; the cross-model seat alone may be missing
  11  after the first merge of item 2 nobody else wrote or changed a comment on the issue, nor on a pull request after its
      own merge, and the issue was not opened again. What the account that runs this wrote does not count, also when it
      asks not to close: GitHub cannot tell the person from a session of theirs
  12  the session holds no posts, and the checks of gh-egress.sh find nothing in the summary, not even to warn about

stdout: one line for each item, `<n> holds — <why>` or `<n> does not hold — <why>`, then `result: …`. When an item does not
hold, the last line is `Close stopped: <step> (item <n>) — <why>`, for the first such item.

The default branch is read as origin has it now; what only this clone has counts for nothing.

Exit 0: all hold · 1: not · 2: usage. There is no argument to go past an item: a person who is there is asked by the skill,
and what they say does not become an answer of this script.

It reads and decides; it writes nothing to GitHub and nothing into the working tree. It fetches the default branch, and a
head of a pull request that the clone does not have, without making a branch or a tag.
"""
import contextlib
import fnmatch
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.realpath(__file__))
LIB = os.path.join(HERE, "lib")
sys.path.insert(0, LIB)
import cloudsession   # noqa: E402
import commentauthor  # noqa: E402
import diagnosis      # noqa: E402
import gh_rest        # noqa: E402
import ghread         # noqa: E402
import issueprs       # noqa: E402
import issuerefs      # noqa: E402
import quotaseat      # noqa: E402
import rendered       # noqa: E402
from verifyhistory import POINTER_RE, REPORT_RE, opening   # noqa: E402

STEPS = {1: "Step 0", 2: "Step 0.7", 3: "Step 0", 4: "Step 1", 5: "Step 1.4", 6: "Step 1.5", 7: "Step 1.55", 8: "Step 1.57",
         9: "Step 1.6", 10: "Step 0.7", 11: "Step 0.7", 12: "Step 4"}


class No(Exception):
    """The item does not hold; the message says why."""


def shown(text):
    return issueprs.shown(text, 200)


def script(name):
    spec = importlib.util.spec_from_file_location("idd_" + name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def run(*cmd, **more):
    """(exit code, stdout, stderr) of one of the plugin's own helpers."""
    try:
        p = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace", timeout=600, **more)
    except (OSError, subprocess.SubprocessError) as exc:
        raise No(f"{os.path.basename(str(cmd[1]))} did not run ({exc.__class__.__name__})") from exc
    return p.returncode, p.stdout, p.stderr


def helper(name, *args):
    return run(*(["bash"] if name.endswith(".sh") else [sys.executable, "-I"]), os.path.join(HERE, name), *args)


def last_line(text):
    lines = [ln for ln in text.splitlines() if ln.strip()]
    return shown(lines[-1]) if lines else "no reason given"


# ── who merged a pull request: a closed list, one function for each kind of merge that counts ───────────────────────────

def by_a_person(pr):
    """The account of a person. GitHub does not say whether the person pressed the button or a session that uses the
    account did."""
    who = pr.get("merged_by") or {}
    name = str(who.get("login") or "")
    return f"merged by {shown(name)}" if who.get("type") == "User" and name and not name.lower().endswith("[bot]") else None


MERGES = (by_a_person,)   # a merge the run itself made (#994) is another function here


# ── what the items read, each thing once ────────────────────────────────────────────────────────────────────────────────

class Case:
    def __init__(self, repo, n, cwd, summary, level):
        self.repo, self.n, self.cwd, self.summary, self.level = repo, n, cwd, summary, level
        self.home = gh_rest.split_repo(repo)[1]
        self.gates, self.scratch = False, None
        self._kept = {}

    def once(self, name, make):
        if name not in self._kept:
            try:
                self._kept[name] = (make(), None)
            except (No, issueprs.Unread, gh_rest.GhError, ghread.Stop) as exc:
                self._kept[name] = (None, exc)
        value, exc = self._kept[name]
        if exc is not None:
            raise exc
        return value

    def write(self, name, text):
        path = os.path.join(self.scratch, name)
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
        return path

    def git(self, *args):
        try:
            p = subprocess.run(["git", "-C", self.cwd, *args], stdin=subprocess.DEVNULL, capture_output=True, timeout=600,
                               env=dict(os.environ, GIT_TERMINAL_PROMPT="0"))
        except (OSError, subprocess.SubprocessError) as exc:
            raise No(f"git {args[0]} did not run") from exc
        if p.returncode != 0:
            raise No(f"git {args[0]} failed: {last_line(p.stderr.decode('utf-8', 'replace'))}")
        return p.stdout.decode("utf-8", "replace")

    def rest(self, repo, tail, what):
        return issueprs._api(repo, tail, what)

    def listed(self, repo, tail, what):
        host, name = gh_rest.split_repo(repo)
        return gh_rest.pages(f"repos/{name}/{tail}", "", host, what, name)

    def issue(self):
        return self.once("issue", lambda: self.rest(self.repo, f"issues/{self.n}", "the issue"))

    def comments_of(self, repo, n):
        stale = script("ic-stale")
        try:
            return stale.comments_of(repo, n)
        except stale.Unread as exc:
            raise No(str(exc)) from exc

    def comments(self):
        return self.once("comments", lambda: self.comments_of(self.repo, self.n))

    def me(self):
        return self.once("me", ghread.session_login)

    def trusted(self, comment):
        return commentauthor.Rule(self.me).counts(comment)

    def name(self, repo, pr):
        return f"{'' if repo == self.repo else issueprs.name_of(repo)}#{pr['number']}"

    def places(self):
        """[(repository, how a pull request there names the issue)]: the issue's own, and origin's when that is another one."""
        def make():
            kind, where = issueprs.place(self.cwd, self.repo)
            if kind not in ("same", "other"):
                if self.gates:   # Step 1.5 looks no further either
                    return [(self.repo, issueprs.reference(self.n))]
                raise No("origin of this clone is not a repository on github.com")
            out = [(self.repo, issueprs.reference(self.n))]
            return out + ([(where, issueprs.reference(self.n, self.home))] if kind == "other" else [])
        return self.once("places", make)

    def pulls(self, state):
        """[(repository, pull request)] that name the issue, from lists that were read whole."""
        def make():
            found, since = [], issueprs.issue_created(self.repo, self.n)
            for repo, rx in self.places():
                complete, prs = issueprs.find(repo, state, rx, since)
                if not complete:
                    raise No(f"the {state} pull requests of {issueprs.name_of(repo)} were not read whole")
                found += [(repo, pr) for pr in prs]
            return found
        return self.once(f"pulls-{state}", make)

    def accepted(self):
        """([(repository, pull request, how it was merged)], why others do not count): the declaring ones merged into the
        default branch in one of the ways of MERGES, the oldest merge first."""
        def make():
            found, why = [], []
            for repo, pr in self.pulls("merged"):
                if not pr["declared"]:
                    continue
                name = self.name(repo, pr)
                one = self.rest(repo, f"pulls/{pr['number']}", f"pull request {name}")
                default = self.rest(repo, "", "the repository").get("default_branch")
                if one.get("merged_at") is None or not default or (one.get("base") or {}).get("ref") != default:
                    why.append(f"{name} was not merged into the default branch")
                    continue
                how = next((h for h in (kind(one) for kind in MERGES) if h), None)
                if how:
                    found.append((repo, pr, f"{name} was {how}"))
                else:
                    why.append(f"{name} was merged by {shown((one.get('merged_by') or {}).get('login') or 'nobody GitHub names')}, "
                               "which is not the account of a person")
            return sorted(found, key=lambda m: m[1]["merged_at"]), why
        return self.once("accepted", make)

    def merges(self):
        """The accepted ones; none is no answer for an item that looks at what was merged."""
        found, why = self.accepted()
        if not found:
            raise No("; ".join(why) or f"no merged pull request declares #{self.n}")
        return found

    def tip(self):
        """The default branch of origin, as fetched now."""
        def make():
            rc, out, _ = helper("origin-repo.py", "default-branch", "--cwd", self.cwd)
            if rc != 0 or not out.strip():
                raise No("the default branch of origin could not be read")
            self.git("fetch", "-q", "--no-tags", "origin", "--", out.strip())
            return self.git("rev-parse", "-q", "--verify", "FETCH_HEAD^{commit}").strip()
        return self.once("tip", make)

    def has(self, sha):
        try:
            self.git("cat-file", "-e", sha + "^{commit}")
            return True
        except No:
            return False

    def whole(self):
        if self.git("rev-parse", "--is-shallow-repository").strip() != "false":
            raise No("the history of this clone is not whole")

    def grep(self):
        """A commit names the issue as `#N`, or as `OWNER/REPO#N` in a separate code repository."""
        own = "".join("\\" + c if c in issuerefs.ERE_SPECIAL else c for c in self.home)
        return f"{issuerefs.git_ere(self.n)}|(^|[^A-Za-z0-9_./-]){own}#{self.n}([^0-9]|$)"

    def commits(self):
        self.whole()
        return self.git("log", "--format=%h", "-E", f"--grep={self.grep()}", self.tip(), "--").split()

    def checklist(self):
        return self.once("checklist", lambda: checklist(self))


# ── item 3: the checklist gate of Step 0 ────────────────────────────────────────────────────────────────────────────────

HEADING = re.compile(r"^ {0,3}(#{1,6})\s+(.*?)\s*#*\s*$")
BOX = re.compile(r"^\s*(?:[-*+]|\d{1,9}[.)])\s*\[(.)\]\s*(.*)$")
NOTE = re.compile(r"\s*[（(].*$")
REASON = re.compile(r"\S\s+(?:—{1,2}|–|--)\s+.*\w")   # `- [~] <item> — <why>`, as Step 0 writes it; or an indented bullet below
PLANS = ("strategy", "implementation plan")


def starts(name, *words):
    """A heading is one of these words, or begins with one and goes on: `Checklist status`."""
    return any(re.match(re.escape(w) + r"(?:$|[\s:：—–])", name) for w in words)


def section_of(names):
    """The section of Step 0 that a line under these headings belongs to, however deep it stands; None: not read."""
    words = (*PLANS, "todo", "tasks", "checklist")
    for outer, inner in (("implementation complete", "checklist"), ("current status", "tasks")):
        at = next((i for i, name in enumerate(names) if starts(name, outer)), None)
        if at is not None:
            if any(starts(name, inner) for name in names[at + 1:]):
                return outer
            words = PLANS
    return next((name for name in names if starts(name, *words)), None)


def boxes_of(body):
    """({section: [(mark, text, has a reason)]}, {Strategy or plan: [a line that is not done]}) of the sections Step 0 reads,
    in one body or comment."""
    lines, out, plans, path = list(issuerefs._outside_fences((body or "").replace("\r\n", "\n"))), {}, {}, []
    for i, line in enumerate(lines):
        h, box = HEADING.match(line), BOX.match(line)
        if h:
            level = len(h.group(1))
            path = [p for p in path if p[0] < level] + [(level, NOTE.sub("", h.group(2)).strip(" *`:：").lower())]
        section = section_of([name for _, name in path])
        if section is None:
            continue
        item = None
        if box:
            following = lines[i + 1] if i + 1 < len(lines) else ""
            reason = bool(REASON.search(box.group(2))) or bool(re.match(r"^\s{2,}[-*+]\s+(?!\[.\])\S", following))
            item = (box.group(1), box.group(2), reason)
            out.setdefault(section, []).append(item)
        if starts(section, *PLANS):
            plans.setdefault(section, [])
            if item is None or blocks(item):
                plans[section].append(line)
    return out, plans


def blocks(item):
    mark, _, reason = item
    return mark not in "xX" and not (mark in "~-" and reason)


def checklist(case):
    """(the items that count, the open ones, the open lines of the Strategy and the plan)."""
    sources, added, plans = {}, {}, {}
    issue = case.issue()
    for text in [issue] + case.comments():   # oldest first: the newest text with a section replaces the older ones
        found, open_lines = boxes_of(text.get("body"))
        if text is issue:
            found.pop("implementation complete", None)   # only the comment of idd-implement says that the work is done
        if case.trusted(text):
            sources.update(found)
            plans.update(open_lines)
            added = {k: v for k, v in added.items() if k not in found}
        else:   # anybody can write here: such a text closes and replaces nothing
            for name, items in found.items():
                added.setdefault(name, []).extend(item for item in items if blocks(item))
    done = sources.get("implementation complete")
    both = list(sources.items()) + list(added.items())
    if done and not any(map(blocks, done)):
        both = [(k, v) for k, v in both if not starts(k, *PLANS)]
    items = [(section, item) for section, its in both for item in its]
    return items, [(section, item) for section, item in items if blocks(item)], [ln for v in plans.values() for ln in v]


NUMERALS = "一二三四五六七八九十"
PART = re.compile(r"(?<![\w/#-])(?i:(PR|pull request|part|phase|stage|batch)) ?(?:#?([1-9])|([1-9][0-9])|([A-H]))(?![\w])")
PART_ZH = re.compile(rf"第 ?([{NUMERALS}]|[1-9][0-9]?) ?[個支]? ?(PR|部分|階段|批|期)|(PR|部分|階段) ?([{NUMERALS}])")
MORE = re.compile(r"\b(?:second|third|another|next|separate|later|follow-?up) (?:PR|pull request)s?\b|"
                  r"\b(?:two|three|four|[2-9]) (?:PRs|pull requests)\b|(?:另一|另外一|下一|後續|之後|分開)[個支]?的? ?PR|[兩二三四2-9] ?[個支] ?PR", re.I)


def parts_of(text):
    """{(whether it is a pull request, its number): as written} of the parts of the work a line names. A letter counts as its
    place in the alphabet."""
    out = {}
    for m in PART.finditer(text):
        number = int(m.group(2) or m.group(3) or 0) or ord(m.group(4)) - ord("A") + 1
        out[m.group(1).lower() in ("pr", "pull request"), number] = m.group(0)
    for m in PART_ZH.finditer(text):
        number = m.group(1) or m.group(4)
        out["PR" in (m.group(2), m.group(3)), int(number) if number.isdigit() else NUMERALS.index(number) + 1] = m.group(0)
    for m in MORE.finditer(text):
        out.setdefault((True, 2), m.group(0))
    return out


def parts_left(case):
    """Stop when the newest Strategy or plan names a further pull request or part. Its boxes stay open after the work is done,
    so it says only what was meant: pull request or part K is taken for done when at least K merges count, and a part also
    when a ticked item of the Implementation Complete names it. What cannot be told is left to a person."""
    items, _, lines = case.checklist()
    named = {}
    for line in lines:
        named.update(parts_of(line))
    done = {p for section, (mark, text, _) in items if section == "implementation complete" and mark in "xX" for p in parts_of(text)}
    left = [p for p in sorted(named, key=lambda p: p[1]) if p[1] > 1 and (p[0] or p not in done)]
    if left:
        merged = len(case.accepted()[0])
        for p in left:
            if p[1] > merged:
                raise No(f"the Strategy or the plan names `{shown(named[p])}`, and {merged} merged pull request(s) count: whether all of it "
                         "is done cannot be told")


# ── item 9: the semantic gate of Step 1.6 ───────────────────────────────────────────────────────────────────────────────

# the line TEST_FILE_RE of Step 1.6; the suite holds the two to one text
TEST_FILE_RE = r"(^|/)(tests?|__tests__|spec)/|tests?\.[^/]*$|(^|/)test_[^/]*$|[._]spec\.[^/]*$"
SPAN = re.compile(r"(?<!`)(`+)(?!`)(.+?)(?<!`)\1(?!`)")
NAMED = re.compile(r"(?![~/-])(?!.*://)[^\s<>{}$\"'()|;=]*[^\s<>{}$\"'()|;=/.]\.[A-Za-z0-9]{1,10}")
BARE = re.compile(r"[^/]+\.(?:py|sh|bash|zsh|md|json|jsonl|ya?ml|toml|tsv|csv|txt|js|mjs|ts|tsx|jsx|swift|rs|go|java|kt|rb|html|css|R|r)")
SPEC_FILE = re.compile(r"openspec/changes/[\w-]+/(?:proposal|design|tasks|spec)\.md")


def paths_in(text):
    """The paths an item names in backticks: with a folder, or a bare file name with the ending of a source or text file."""
    for _, span in SPAN.findall(text):
        span = re.sub(r":\d+(?:[-–]\d+)?$", "", span.strip())
        if NAMED.fullmatch(span) and ("/" in span or BARE.fullmatch(span)):
            yield span


def among(path, files):
    """A path may be written from some folder down; a glob stands for the files it matches."""
    if any(c in path for c in "*?"):
        return any(fnmatch.fnmatchcase(f, path) or fnmatch.fnmatchcase(f, "*/" + path) for f in files)
    return path in files or any(f.endswith("/" + path) for f in files)


def semantic(case):
    """(how many items a check fitted, how many none fitted, the warnings)."""
    case.whole()
    tip, grep, claims = case.tip(), case.grep(), script("test-claims").claims
    if not case.commits():
        raise No(f"the semantic gate did not run: no commit references #{case.n}")
    log = case.git("-c", "core.quotepath=off", "log", "--diff-merges=first-parent", "--no-renames", "--name-only", "-E",
                   f"--grep={grep}", "--pretty=format:", tip, "--")
    changed = {f for f in log.split("\n") if f}
    rc, out, err = helper("close-final-state.py", "--cwd", case.cwd, "--grep", grep, "--at", tip)
    if rc != 0:
        raise No(f"the semantic gate did not run: {last_line(err)}")
    gone = {row.split("\t")[1] for row in out.splitlines() if row.count("\t") >= 1}
    tree = set(case.git("-c", "core.quotepath=off", "ls-tree", "-r", "--name-only", "--full-tree", tip).split("\n"))
    is_test = re.compile(TEST_FILE_RE, re.I).search
    tests = {f for f in changed if is_test(f)}
    only_run = {f for f in tree if f and is_test(f)} - changed
    warnings, passed, unchecked = [], 0, 0
    quoted = sorted(f for f in changed if f.startswith('"'))
    if quoted:
        warnings.append(f"file names that git quotes were not checked: {shown(quoted[0])}")
    for _, (mark, text, _) in case.checklist()[0]:
        if mark not in "xX":
            continue
        before, claim, paths = len(warnings), claims(text), list(paths_in(text))
        for p in paths:
            if among(p, gone) and not among(p, changed - gone):
                warnings.append(f"`{shown(p)}` was added for the issue and deleted again")
        spec = SPEC_FILE.search(text)
        missing = [p for p in paths if not among(p, changed) and p != "README.md" and not p.endswith("/README.md")
                   and not (p.startswith("docs/") and p.endswith(".md")) and not (is_test(p) if claim else among(p, only_run))]
        if claim and not tests - gone:
            warnings.append(f"an item claims test work and no test file of the issue is there: {shown(text)}")
        elif not claim and spec:
            if spec.group(0) not in tree:
                warnings.append(f"`{spec.group(0)}` does not exist on the default branch")
        else:
            warnings += [f"`{shown(p)}` is named and no commit of the issue changed it" for p in missing]
        if len(warnings) == before:
            if claim or spec or any(among(p, changed) for p in paths):
                passed += 1
            else:
                unchecked += 1
    return passed, unchecked, warnings


# ── item 10: the newest verify report ───────────────────────────────────────────────────────────────────────────────────

CROSS = re.compile(r"(?:codex\b|cross-model)", re.I)
OTHER_SEATS = re.compile(r"requirements|logic|security|regression|devil", re.I)


def only_cross_model_missing(html, gate):
    """Whether everything the report says is missing in the round is the cross-model seat. What cannot be told is no."""
    lines = [(block, rendered.line_text(run)) for block, run, _ in rendered.lines(rendered.parse(html))]
    gaps, on, headings = [], False, 0
    for block, text in lines:
        if rendered.heading_level(block) is not None or block.tag in rendered.HEADINGS:
            on = text.lower().startswith("process gaps")
            headings += on
        elif on:
            gaps.append(text)
    if sum("process gaps" in text.lower() for _, text in lines) != headings or (headings and not gaps):
        return False
    if any(not CROSS.match(g) or OTHER_SEATS.search(g) or quotaseat.stand_in(g) for g in gaps):
        return False
    counts = [m for m in (re.match(r"^(\d+) / (\d+) reviewers completed\b", text) for _, text in lines) if m]
    if len(counts) != 1:
        return False
    absent = bool(gaps) or gate.get("cross_model") in ("not run", "not completed")
    return int(counts[0].group(2)) - int(counts[0].group(1)) in ((0, 1) if absent else (0,))


LINKED = re.compile(r"#issuecomment-([0-9]+)")


def newest_report(case):
    """The newest trusted verify report: on the issue, on the pull requests its pointers name, and on the merged ones that
    declare it. A report that names another issue counts when a pointer leads to its pull request; without one it is not
    known whether it is about this issue, and a newest report like that is no answer. Nor is a pointer without its report."""
    pools, pointers = {(case.repo, case.n): case.comments()}, []
    for c in case.comments():
        m = POINTER_RE.match(opening(c.get("body") or ""))
        if m and case.trusted(c):
            pointers.append((c, (case.repo, int(m.group(1)))))
    merged = [(repo, pr["number"]) for repo, pr in case.pulls("merged") if pr["declared"]]
    for where in [at for _, at in pointers] + merged:
        if where not in pools:
            pools[where] = case.comments_of(*where)
    led = {at for _, at in pointers}
    found = [(c, where) for where, pool in pools.items() for c in pool
             if REPORT_RE.match(opening(c.get("body") or "")) and case.trusted(c)]
    if not found and not pointers:
        raise No("there is no verify report by a trusted author")
    newest, where = max(found, key=lambda f: (str(f[0].get("created_at")), f[0].get("id") or 0), default=({}, None))
    for c, at in pointers:
        link = LINKED.search(c.get("body") or "")
        there = [r for r, place in found if place == at and (not link or str(r.get("id")) == link.group(1))]
        if not there and str(c.get("created_at")) >= str(newest.get("created_at") or ""):
            raise No(f"{shown(c.get('html_url'))} points to a verify report that is not there, or not by a trusted author")
    other = re.match(r"^## Verify: #([0-9]+)", opening(newest.get("body") or ""))
    if other and int(other.group(1)) != case.n and where not in led:
        raise No(f"{shown(newest.get('html_url'))} is the newest report and names #{other.group(1)}; no pointer says that it is about "
                 f"#{case.n} too")
    return newest


def reverted(case, merged, tip):
    """The commit of the default branch that takes back one of these merges and was not taken back itself, or None."""
    log = case.git("log", "--format=%H%x00%s%x00%B%x1e", "-E", "--grep=^(This reverts commit|Reverts) ", tip, "--")
    rows = []
    for entry in filter(None, (e.strip("\n") for e in log.split("\x1e"))):
        sha, subject, text = entry.split("\x00")
        rows.append((sha, subject, set(re.findall(r"This reverts commit ([0-9a-f]{7,64})", text)),
                     {(name.lower(), int(n)) for name, n in re.findall(r"(?m)^Reverts ([\w.-]+/[\w.-]+)?#([0-9]{1,9})\b", text)}))

    def undone(sha, home, number, seen=()):
        for by, subject, commits, numbers in rows:
            if by in seen or by == sha or not (any(sha.startswith(c) for c in commits) or {("", number), (home, number)} & numbers):
                continue
            own = re.search(r"\(#([0-9]{1,9})\)$", subject)   # the pull request this revert came in with
            if not undone(by, home, int(own.group(1)) if own else 0, (*seen, sha)):
                return by
        return None
    for repo, pr, _ in merged:
        if not pr["merge_sha"]:
            raise No(f"GitHub names no merge commit of {case.name(repo, pr)}, so whether it was reverted cannot be told")
        by = undone(pr["merge_sha"], issueprs.name_of(repo).lower(), pr["number"])
        if by:
            return f"{case.name(repo, pr)} was reverted on the default branch by {by[:9]}"
    return None


def branch_left(case, merged, tip):
    """A branch `idd/N` or `idd/N-*`, here or on origin, with commits that did not land, or None. One that holds nothing
    beyond the head of a merge that counts landed with it: a squash leaves those commits out of the default branch."""
    ours = re.compile(rf"refs/heads/(idd/{case.n}(?:-.*)?)")
    here = case.git("for-each-ref", "--format=%(objectname)%09%(refname)", "refs/heads/idd/")
    there = case.git("ls-remote", "origin", "refs/heads/idd/*")
    for place, rows in (("here", here), ("on origin", there)):
        for sha, _, ref in (row.partition("\t") for row in rows.splitlines()):
            m = ours.fullmatch(ref)
            if not m:
                continue
            if place != "here":
                case.git("fetch", "-q", "--no-tags", "origin", "--", ref)
            heads = [tip] + [pr["sha"] for _, pr, _ in merged if case.has(pr["sha"])]
            if case.git("rev-list", "-n", "1", sha, "--not", *heads, "--").strip():
                return f"the branch {shown(m.group(1))} {place} has commits that are not on the default branch"
    return None


# ── the twelve items ────────────────────────────────────────────────────────────────────────────────────────────────────

def diagnosis_type(case):
    body, _ = diagnosis.latest(case.comments(), case.me)
    rc, out, _ = run("bash", "-c", '. "$0" && idd_diagnosis_type "$1"', os.path.join(LIB, "actionability.sh"), body)
    return out.strip() if rc == 0 else "unknown"


def item_1(case):
    if case.issue().get("state") != "open":
        raise No("the issue is not open")
    kind = diagnosis_type(case)
    if kind in ("none", "unknown"):
        raise No("the type of the issue cannot be read from a trusted Diagnosis")
    if kind == "meeting":
        raise No("the issue is a meeting, and a person settles its decisions")
    rc, out, _ = helper("issue-labels.py", "type-signals", "--repo", case.repo, "--issue", str(case.n))
    if rc != 0 or " DECLARES_MEETING=no " not in f" {' '.join(out.split())} ":
        raise No(f"the Diagnosis says {kind}, and a label or the body says meeting or could not be read")
    return f"type {kind}"


def item_2(case):
    return "; ".join(how for _, _, how in case.merges())


def item_3(case):
    if case.gates and diagnosis_type(case) == "meeting":
        return "a meeting: its own gate, in Step 0, decides"
    items, left, _ = case.checklist()
    if left:
        section, (mark, text, _) = left[0]
        raise No(f"{len(left)} item(s) are open or have no reason, the first under {section}: [{mark}] {shown(text)}"
                 + ("" if mark not in "~-" else " (write the reason as `<item> — <reason>`)"))
    if not case.gates:   # a person who says to go on has settled that
        parts_left(case)
    return f"{len(items)} item(s), none open" if items else "there is no checklist (an older issue)"


def item_4(case):
    found = case.commits()
    if not found:
        raise No(f"no commit on the default branch references #{case.n}")
    return f"{len(found)} commit(s) reference #{case.n}"


def item_5(case):
    rc, out, err = helper("process-attachments.sh", "verify", str(case.n), "--cwd", case.cwd, "--repo", case.repo)
    if rc != 0:
        raise No(last_line(err))
    if "No manifest" not in out:
        return "as the manifest has them"
    if cloudsession.is_cloud():
        texts = "\n".join(str(t.get("body") or "") for t in [case.issue()] + case.comments())
        p = subprocess.run([sys.executable, "-I", os.path.join(LIB, "attachment_links.py"), "github.com"], input=texts,
                           capture_output=True, text=True)
        if p.returncode != 0 or p.stdout.strip():
            raise No("the issue has attachments, and this container has no manifest of them")
    return "no manifest here: no attachment was handled"


def item_6(case):
    rc, out, err = helper("check-existing-work.sh", "--cwd", case.cwd, "--skip-branches", case.repo, str(case.n))
    try:
        got = json.loads(out)
        errors, evidence = got["errors"], got["issues"][str(case.n)]["evidence"]
    except (ValueError, KeyError, TypeError):
        raise No(f"the open pull requests could not be read: {last_line(err)}") from None
    if any(re.search("--state open|open PR list|gh issue view", e) for e in errors):
        raise No("the open pull requests were not read whole")
    names = [f"#{e.get('pr')}" for e in evidence if e.get("kind") in ("E1", "E2")]
    names += [case.name(repo, pr) for repo, pr in case.pulls("open")]
    if names:
        raise No(f"an open pull request references the issue: {', '.join(dict.fromkeys(names))}")
    return "none references the issue"


def item_7(case):
    found, merged = case.pulls("merged"), case.accepted()[0]
    case.whole()
    tip, origin = case.tip(), case.places()[-1][0]
    for repo, pr in found:
        name = case.name(repo, pr)
        if not case.has(pr["sha"]):
            if repo != origin:   # the same number is another pull request there
                raise No(f"the head of {name} is not in this clone")
            with contextlib.suppress(No):
                case.git("fetch", "-q", "--no-tags", "origin", "--", f"refs/pull/{pr['number']}/head")
        rc, out, err = helper("check-merge-completeness.sh", "--repo", case.cwd, "--branch", pr["sha"], "--baseline", tip)
        if rc == 3:
            raise No(f"commits of {name} are not on the default branch: {last_line(out)}")
        if rc != 0:
            raise No(f"whether {name} landed could not be told: {last_line(err)}")
    why = reverted(case, merged, tip) or branch_left(case, merged, tip)
    if why:
        raise No(why)
    if not found:
        return "no merged pull request names the issue, so there is no content to look for (item 2)"
    return f"what {len(found)} merged pull request(s) brought is on the default branch"


def item_8(case):
    def asked(*args):
        _, out, _ = helper("spec-change.py", *args)
        try:
            return json.loads(out)
        except ValueError:
            return {}
    rc, body, _ = helper("spec-change.py", "ic", "--comments", case.write("comments.json", json.dumps(case.comments())))
    if rc != 0:
        raise No("the Implementation Complete could not be looked up")
    path, ref = case.write("ic.md", body), "HEAD"
    if asked("declared", "--file", path).get("form") == "change":
        where = asked("archive-ref", "--cwd", case.cwd)
        if where.get("status") not in ("local", "remote"):
            raise No(f"archive-ref: {shown(where.get('reason') or 'no answer')}")
        ref = where["ref"] if where["status"] == "local" else case.tip()
    got = asked("archived", "--file", path, "--cwd", case.cwd, "--ref", ref)
    if got.get("status") != "pass":
        raise No(shown(got.get("reason") or "spec-change.py gave no answer"))
    return shown(got.get("reason"))


def item_9(case):
    passed, unchecked, warnings = semantic(case)
    if warnings:
        raise No(f"{len(warnings)} warning(s): " + "; ".join(warnings[:3]))
    return f"{passed} passed, 0 warnings, {unchecked} unchecked"


def item_10(case):
    newest = newest_report(case)
    if not case.accepted()[0]:
        raise No("no merge counts (item 2), so there is none to compare the report with")
    html = newest.get("body_html") or ""
    rc, out, _ = helper("verify-gate.py", "--html-file", case.write("report.html", html), "--expect-sha", case.merges()[-1][1]["sha"])
    try:
        gate = json.loads(out)
    except ValueError:
        gate = {"status": "unparseable", "reason": "verify-gate.py gave no answer"}
    where = shown(newest.get("html_url"))
    if gate.get("status") == "unparseable":
        raise No(f"{where} does not say PASS for what was merged: {shown(gate.get('reason'))}")
    if gate.get("verdict") != "PASS" or gate.get("blocking") != 0:
        raise No(f"{where}: {shown(gate.get('reason'))}")
    if gate.get("process_gaps") is not False:
        if not only_cross_model_missing(html, gate):
            raise No(f"{where}: a reviewer other than the cross-model seat is missing, or that cannot be told")
        return f"{where}: PASS; the cross-model seat did not review — write that into ### Verification"
    return f"{where}: PASS"


def item_11(case):
    me, merged = case.me().lower(), [m for m in case.pulls("merged") if m[1]["declared"]]
    if not case.accepted()[0]:
        raise No("no merge counts (item 2), so there is none to look after")
    since = case.merges()[0][1]["merged_at"]

    def others(entries, at, keys=("created_at", "updated_at")):
        for e in entries:
            when = [e.get(key) for key in keys]
            if not all(isinstance(w, str) for w in when):
                raise No("a comment has no time")
            if max(when) > at and str((e.get("user") or {}).get("login") or "").lower() != me:
                return shown((e.get("user") or {}).get("login") or "a deleted account")
        return None
    who = others(case.comments(), since)
    if who:
        raise No(f"{who} commented on the issue, or changed a comment, after the merge")
    for repo, pr in merged:
        n, at = pr["number"], pr["merged_at"]
        what = f"pull request {n}"
        reviews = [r for r in case.listed(repo, f"pulls/{n}/reviews", what) if r.get("submitted_at")]
        who = (others(case.comments_of(repo, n), at) or others(case.listed(repo, f"pulls/{n}/comments", what), at)
               or others(reviews, at, ("submitted_at",)))
        if who:
            raise No(f"{who} commented on {what}, or changed a comment, after the merge")
    for e in case.listed(case.repo, f"issues/{case.n}/events", "the events of the issue"):
        if e.get("event") == "reopened" and not str(e.get("created_at") or "9") <= since:
            raise No("the issue was opened again after the merge")
    return f"nothing by anybody else since {since}"


def item_12(case):
    if cloudsession.is_cloud():
        rc, kind, _ = run("bash", "-c", '. "$0"; idd_cloud_hold_kind; idd_cloud_hold_reason', os.path.join(LIB, "cloud-session.sh"))
        kind, _, why = kind.partition("\n")
        if kind != "none":
            raise No(f"this session holds its posts ({shown(kind) or 'unreadable'}): {shown(why)}")
    if case.summary is None:
        return "no hold; the summary is not written yet, so its text was not checked"
    rc, _, err = helper("gh-egress.sh", "check", "--body-file", case.summary, "--scrub-attested", case.level)
    first = next((ln for ln in err.splitlines() if "gh-egress" in ln), "")
    if rc != 0:
        raise No(f"gh-egress.sh refuses the summary (exit {rc}): {shown(first)}")
    if first:   # at the levels warn and light it only warns, and nobody would read that
        raise No(f"gh-egress.sh warns about the summary: {shown(first)}")
    return "no hold, and the checks find nothing in the summary"


ITEMS = {n: globals()[f"item_{n}"] for n in range(1, 13)}
GATES = (3, 6, 8)   # what refuses whoever asks


def main(argv):
    allowed, opts, i = {"--repo", "--issue", "--cwd", "--summary", "--scrub-level", "--only"}, {}, 0
    while i < len(argv) and argv[i] in allowed and argv[i] not in opts and i + 1 < len(argv):
        opts[argv[i]] = argv[i + 1]
        i += 2
    summary = opts.get("--summary", "")
    ok = (i == len(argv) and {"--repo", "--issue", "--cwd", "--summary"} <= set(opts) and os.path.isdir(opts["--cwd"])
          and re.fullmatch(r"[1-9][0-9]{0,8}", opts["--issue"]) and (summary == "none" or os.path.isfile(summary))
          and opts.get("--scrub-level", "enforce") in ("enforce", "warn", "light")
          and opts.get("--only", "gates") == "gates")
    if ok:
        try:
            gh_rest.split_repo(opts["--repo"])
        except gh_rest.UsageError:
            ok = False
    if not ok:
        print("close-conditions: usage: close-conditions.py --repo R --issue N --cwd DIR --summary FILE|none "
              "[--scrub-level enforce|warn|light] [--only gates]", file=sys.stderr)
        return 2
    case = Case(opts["--repo"], int(opts["--issue"]), os.path.abspath(opts["--cwd"]),
                None if summary == "none" else os.path.abspath(summary), opts.get("--scrub-level", "enforce"))
    case.gates = "--only" in opts
    items = {n: item for n, item in ITEMS.items() if n in GATES or not case.gates}
    left, first = [], ""
    with tempfile.TemporaryDirectory(prefix="idd-close-conditions-") as case.scratch:
        for n, item in items.items():
            try:
                word, why = "holds", item(case)
            except Exception as exc:   # whatever could not be read does not hold
                known = isinstance(exc, (No, issueprs.Unread, gh_rest.GhError, ghread.Stop))
                word, why = "does not hold", " ".join((str(exc) if known else f"it could not be read ({exc.__class__.__name__})").split())
                left.append(n)
                first = first or f"Close stopped: {STEPS[n]} (item {n}) — {why}"
            print(f"{n} {word} — {why}", flush=True)
    if left:
        print(f"result: {len(left)} of {len(items)} do not hold: {', '.join(map(str, left))}")
        print(first)
        return 1
    if case.gates:
        print("result: the gates of items 3, 6 and 8 hold; nothing was looked at beyond them")
        return 0
    print("result: nothing is left to ask a person" + ("; run it again with the summary before it is posted" if summary == "none" else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

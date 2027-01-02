"""verifyhistory.py — the earlier verify rounds of an issue, and what a new round adds to them (#578, #596, #647, #782, #894, #981).

`collect` reads the verify reports, fix plans and decisions on GitHub. `settled_text` is what the next round's reviewers
get of them. `section` is the part of a report that `verify-round.py check` writes: where each thing to fix is, whether
the last fix brought it, how large the change has become, and whether the rounds go round in circles. Where a line comes
from is read from git, never judged. `small_fix` says whether what changed since the last full round is small enough for a
round with fewer reviewers.
"""
import itertools
import os
import re

import rendered
import reviewrules
from ghread import Stop, TRUSTED, can_write, git, issue_comments

HIGH = ("CRITICAL", "HIGH", "P0", "P1")
LOW = ("LOW", "INFO", "P3")
TITLE = "### Rounds so far"
COLUMNS = ("Round", "Row", "Where", "Kind of defect", "Came from")
LAST_FIX, THIS_CHANGE, BEFORE, NO_LINE = "the last fix", "an earlier part of this change", "before this change", "no line given"
KIND_MAX = 60
FINDING_MAX, BODY_MAX, COMMITS_MAX = 300, 3000, 20
# What `small_fix` allows (#578): so many changed lines since the last full round at most, and at most one in SMALL_PART of all
# that the change has. Both numbers are our choice.
SMALL_LINES, SMALL_PART = 150, 3
FULL, SMALL = "full", "small-fix"
SHAPE_RE = re.compile(r"^Review shape: (.*)$")   # verify-round.py shape_line
START_RE = re.compile(rf"{FULL}; requirements ([0-9a-f]{{64}})")   # … of a full round in which every reviewer completed
LOOP_RE = re.compile(r"^Convergence: (first round|no loop seen|going round|not checked)\b")
RANGE_RE = re.compile(r"^Reviewed\s*[:：]\s*([0-9a-f]{40})\.\.([0-9a-f]{40})$")
REPORT_RE = re.compile(r"^## Verify(?:: #[0-9]+| Report\b)")
POINTER_RE = re.compile(r"^## Verify \(via PR #([0-9]+)\)")   # idd-verify's pointer on an issue to a report on a PR
PLAN_RE = re.compile(r"^## Implementation Plan \(fix round", re.MULTILINE)
LEFT_RE = re.compile(r"^Not fixed ?: ?row #?([0-9A-Za-z]+) ?[,:] ?(\S.*)$")   # **Not fixed**: row 4, <why>, as drawn (#894)
STRUCK = ("del", "s", "strike")
DECISION_RE = re.compile(r"^\s*<!-- idd:comment type=decision\b")
CLASS_WORD_RE = re.compile(r"^\W*(?:blocking|in-scope|follow-?up|rejected|needs? decision)", re.IGNORECASE)


class BadPlaces(Exception):
    """The map of rows to places does not fit the report; the message lists why."""


# ── reading the earlier rounds ─────────────────────────────────────────────

def opening(body):
    """The first line a person sees: whole-line HTML comments above it are skipped."""
    for line in (body or "").lstrip("\ufeff").splitlines():
        if line.strip() and not re.fullmatch(r"\s*<!--.*-->\s*", line):
            return line.rstrip()
    return ""


def is_ancestor(cwd, old, new):
    """Whether `old` is in the history of `new`. A commit this clone does not have is not."""
    try:
        git(cwd, "merge-base", "--is-ancestor", old, new)
        return True
    except Stop:
        return False


def read_report(comment):
    """One verify report as GitHub draws it, or None when it names no reviewed range."""
    root = rendered.parse(comment.get("body_html") or "")
    found = [RANGE_RE.match(rendered.line_text(run)) for _, run, _ in rendered.lines(root)]
    found = [m for m in found if m]
    if len(found) != 1:
        return None
    said = [line for _, run, _ in rendered.lines(root) for line in rendered.raw_line_texts(run)]

    def one(pattern):   # what the one line says that reads so; "" when there is none, or a second one
        got = [m.group(1) for m in map(pattern.match, said) if m]
        return got[0] if len(got) == 1 else ""
    start = START_RE.fullmatch(one(SHAPE_RE))
    rows, places = [], []
    for table in rendered.tables([root]):
        got = rendered.table_rows(table)
        head = got[0][1] if got and got[0][0] else []
        body = [cells for _, cells in got[1:] if len(cells) == len(head)]
        if head and head[-1] == "Action" and "Severity" in head:
            rows += [{"row": c[0].strip("# "), "severity": x["Severity"].upper(), "action": c[-1],
                      "finding": x.get("Finding", ""), "source": x.get("Source", "")} for c in body for x in [dict(zip(head, c))]]
        elif tuple(head) == COLUMNS:
            numbers = [int(c[0]) for c in body if c[0].isdigit()]
            places = [{"row": c[1], "where": c[2].removeprefix("./"), "kind": c[3], "from": c[4]}
                      for c in body if c[0].isdigit() and int(c[0]) == max(numbers) and c[1] != "-"]
    return {"url": comment.get("html_url") or "", "at": comment.get("created_at") or "", "base": found[0].group(1),
            "head": found[0].group(2), "rows": rows, "places": places, "loop": one(LOOP_RE),
            "full": start.group(1) if start else ""}   # of a complete full round: what was asked for, as a digest (#578)


def standing(node):
    """The text of an element, or of a run of them, without what is struck out."""
    if isinstance(node, str):
        return node
    return "" if getattr(node, "tag", "") in STRUCK else "".join(map(standing, getattr(node, "children", node)))


def left_rows(comment):
    """{row: why} of the `**Not fixed**: row <n>, <why>` lines of a fix plan as GitHub draws it (#894): in no quote and in no
    code block, and without what is struck out. A line without a row or without a reason is none: the row stays a claim to
    check."""
    out = {}
    for el, run, _ in rendered.lines(rendered.parse(comment.get("body_html") or "")):
        if el.tag != "blockquote" and rendered.ancestor(el, {"blockquote", *STRUCK}) is None:
            found = [LEFT_RE.match(line) for line in rendered.raw_line_texts([standing(run)])]
            out.update({m.group(1): m.group(2) for m in found if m})
    return out


def collect(cwd, repo, numbers, base, head):
    """{"rounds", "plans", "decisions", "left_out"} of the issues (and the pull request) `numbers`. A report counts when an
    account with write access posted it and the head it reviewed is an earlier commit of the change under review: a report
    about another attempt, or about a commit nobody has any more, settles nothing here. Two reports on one commit: the later.
    `left_out`: when each report of such an account was posted that does not count (#578).
    A fix plan is about the last report before it, counted or not; of two plans about one report the later says what was
    left (`left` of the round)."""
    comments, todo, seen = {}, list(numbers), set()
    while todo:   # a pointer on an issue names the pull request that holds the report: its comments are read too
        n = todo.pop(0)
        if n in seen:
            continue
        seen.add(n)
        for c in issue_comments(repo, n):
            if c.get("assoc") in TRUSTED and can_write(repo, c.get("login")):
                comments[c["id"]] = c
                m = POINTER_RE.match(opening(c.get("body")))
                if m:
                    todo.append(m.group(1))
    by_head, plans, decisions, about, left_out = {}, [], [], None, []
    for c in sorted(comments.values(), key=lambda c: (c.get("created_at") or "", c["id"])):
        body, text = c.get("body") or "", {"url": c.get("html_url") or "", "at": c.get("created_at") or "", "body": c.get("body") or ""}
        if REPORT_RE.match(opening(body)):
            about = r = read_report(c)
            if r and r["head"] != head and is_ancestor(cwd, r["head"], head) and not is_ancestor(cwd, r["head"], base):
                replaced = by_head.pop(r["head"], None)
                left_out += [replaced["at"]] if replaced else []
                by_head[r["head"]] = r
            else:
                left_out.append(text["at"])
        elif PLAN_RE.search(body):
            plans.append(text)
            if about:
                about["left"] = left_rows(c)
        elif DECISION_RE.match(body):
            decisions.append(text)
    # in the order of the commits they reviewed, not of the comments: a report of an older commit posted again later is
    # still the earlier round
    rounds = sorted(by_head.values(), key=lambda r: int(git(cwd, "rev-list", "--count", r["head"])))
    return {"rounds": rounds, "decisions": decisions, "left_out": left_out,
            "plans": [p for p in plans if rounds and p["at"] >= rounds[0]["at"]]}


# ── what the reviewers get of them (#596) ──────────────────────────────────

def mark(row, commits, left=()):
    """How an item of an earlier round stands. Nothing here says that a defect is gone: a fix is a claim to check, and
    what only the coordinator set aside (Rejected, a serious finding filed for later) stays open. `left`: the rows the fix
    plan says were not fixed (#894). Only an In-scope fix row that does not hold a merge can be left so: a reviewer does not
    report it again, and the coordinator copies it into the next report, which `dropped` checks. Any other one is open, so
    that the reviewers report it again."""
    if row["action"] in ("Blocking", "In-scope fix"):
        if row["row"] in left:
            return "not fixed" if row["action"] == "In-scope fix" and row["severity"] in LOW else "open"
        if commits:
            return "fix claimed"
    if row["action"] == "Follow-up" and row["severity"] not in HIGH:
        return "left out of this issue"
    return "open"


def dropped(last, rows):
    """The rows of the round `last` that its fix plan left `not fixed` and that have no Blocking or In-scope fix row of their
    own in the new report, `rows` (#894). Without them the new report would count nothing to fix, the run would merge, and
    nobody would file them. Compared by letters and digits: the text may stand among other words. One row of the report
    stands for one row that was left; a row is missing only when no way to give them out leaves it one."""
    def plain(text):
        return re.sub(r"\W+", "", text).casefold()
    now, left = [plain(r["finding"]) for r in rows if r["action"] in ("Blocking", "In-scope fix")], last.get("left") or {}
    kept = [x for x in last["rows"] if mark(x, (), left) == "not fixed" and plain(x["finding"])]
    owner = {}   # a row of the report → the row that was left which it holds
    for k, x in enumerate(kept):   # first the rows that are there word for word: when one has to be missing, it is another
        j = next((j for j, text in enumerate(now) if j not in owner and text == plain(x["finding"])), None)
        if j is not None:
            owner[j] = k

    def give(k, tried):   # an augmenting path: a row of the report changes hands when its owner can take another
        for j, text in enumerate(now):
            if j not in tried and plain(kept[k]["finding"]) in text:
                tried.add(j)
                if j not in owner or give(owner[j], tried):
                    owner[j] = k
                    return True
        return False
    return [x for k, x in enumerate(kept) if k not in owner.values() and not give(k, set())]


def cut(text, limit):
    return text if len(text) <= limit else text[:limit].rstrip() + " … (cut here; the rest is on GitHub)"


def settled_text(cwd, got, head):
    rounds, out = got["rounds"], []
    for k, r in enumerate(rounds, 1):
        until = rounds[k]["head"] if k < len(rounds) else head
        log = git(cwd, "log", "--no-merges", "--format=%h %s", f"{r['head']}..{until}").splitlines()
        out.append(f"## Round {k}: {r['url']}\nreviewed up to {r['head']}; commits after it, up to the next round: "
                   + ("; ".join(log[:COMMITS_MAX]) + ("; …" if len(log) > COMMITS_MAX else "") if log else "none"))
        left = r.get("left") or {}
        for x in r["rows"]:
            stands = mark(x, log, left)
            out.append(f"- row {x['row']}, {x['severity']}, {x['action']} — {stands}: {cut(x['finding'], FINDING_MAX)}"
                       + (f" [the fix plan says it was not fixed: {cut(left[x['row']], FINDING_MAX)}]" if x["row"] in left else "")
                       + (" [the row stays in the next report]" if stands == "not fixed" else ""))
        out += [] if r["rows"] else ["- no finding"]
    for title, items in (("The plans of the fix rounds", got["plans"]), ("Decisions on the issue", got["decisions"])):
        if items:
            out.append(f"## {title}")
            out += [f"{x['url']}\n{cut(x['body'], BODY_MAX)}" for x in items]
    return "\n\n".join(out)


# ── what a report says about the rounds (#647, #782) ───────────────────────

def to_fix(rows):
    """The rows that keep a round from being clean: the Blocking ones, or, without any, the In-scope fix ones above LOW."""
    blocking = [r for r in rows if r["action"] == "Blocking"]
    return blocking or [r for r in rows if r["action"] == "In-scope fix" and r["severity"] not in LOW]


def came_from(cwd, at, base, head, last):
    """Where the line `path:line` at `head` was written: before this change, by the last fix, or earlier in this change."""
    path, _, line = at.rpartition(":")
    if not path or not line.isdigit():
        return NO_LINE
    commit = git(cwd, "blame", "--porcelain", "-L", f"{line},{line}", head, "--", path).split()[0].lstrip("^")
    if is_ancestor(cwd, commit, base):
        return BEFORE
    return LAST_FIX if last and not is_ancestor(cwd, commit, last) else THIS_CHANGE


def parts(where):
    """(path, ":line" or "") of a place."""
    return re.fullmatch(r"(.*?)(:[0-9]+)?", where, re.DOTALL).groups("")


def locate(cwd, rows, places, base, head, last):
    """The places of this round's rows to fix. `places`: {row: {"at": "path", "path:line" or "none", "kind": "…"}}. The path may
    be written as `./a` or from the root of the disk; it is kept as git names it (#981)."""
    out, bad = [], []
    for r in to_fix(rows):
        p = places.get(r["row"])
        at, kind = (str(p.get("at") or ""), rendered.norm(str(p.get("kind") or ""))) if isinstance(p, dict) else ("", "")
        name = f"row {r['row']}"
        if not at or not kind:
            bad.append(f"{name} has no place: write {{\"{r['row']}\": {{\"at\": \"path:line\", \"kind\": \"…\"}}}} (\"at\": \"none\" "
                       "when the finding is that something is missing)")
            continue
        if len(kind) > KIND_MAX or re.search(r"[|`<>#]", kind) or CLASS_WORD_RE.match(kind):
            bad.append(f"{name}: the kind is a short name of the defect (up to {KIND_MAX} characters, without | ` < > # and "
                       "not starting with an Action)")
            continue
        path, line = parts(at)
        path = os.path.relpath(os.path.join(cwd, path), cwd)
        try:
            if re.search(r"[|`\r\n]", at):
                raise Stop("the path holds a character a table cannot show")
            # with `./`: git reads a path that starts with `:` as something else than a name
            if at != "none" and not git(cwd, "ls-tree", "-r", "--name-only", head, "--", "./" + path):
                raise Stop("no such file at the reviewed commit; a file that is missing is `\"at\": \"none\"`")
            out.append({"row": r["row"], "where": path + line, "kind": kind,
                        "from": NO_LINE if at == "none" else came_from(cwd, path + line, base, head, last)})
        except Stop as exc:
            bad.append(f"{name}: {at} could not be found at the reviewed commit ({exc})")
    if bad:
        raise BadPlaces("\n".join(bad))
    return out


def path_of(place):
    return parts(place["where"])[0]


def names_at(cwd, commit):
    """{a path as a report gives it back: the path} of every file of `commit`; each path also stands for itself. A report shows
    a path in a code span, so GitHub changes nothing in it: only what `norm` levels is lost when it is read."""
    names = [entry.partition("\t")[2] for entry in git(cwd, "ls-tree", "-r", "-z", commit).split("\0") if entry]
    return {**{rendered.norm(n): n for n in names}, **{n: n for n in names}}


def with_gone(cwd, rounds, head):
    """The places of every earlier round, each with the path git names at the head of that round, and with `gone`: that file is
    not at the head of the next round. A path that names no file there (reports had no code spans before #981, and GitHub drew
    `__init__.py` in bold) stays as it was read, and it is not gone."""
    files, out = [names_at(cwd, h) for h in [r["head"] for r in rounds] + [head]], []
    for r, here, later in zip(rounds, files, files[1:]):
        out.append([])
        for p in r["places"]:
            read, line = parts(p["where"])
            path = here.get(read) or here.get(read.strip(), read)
            out[-1].append(dict(p, where=path + line, gone=path in here and later.get(path) != path))
    return out


def again(before, now):
    """Whether `now` is the defect `before`, one round later (#981): the same kind, and in the same file, or on a line the fix
    between the two rounds wrote, or after the file of `before` is gone."""
    return (before["kind"].casefold() == now["kind"].casefold() and "none" not in (before["where"], now["where"])
            and (path_of(before) == path_of(now) or now["from"] == LAST_FIX or before["gone"]))


def convergence(rounds):
    """(state, reason) for the places of every round, oldest first. Two signs of a loop and no other (#782): all that
    held each of the last two rounds came from the fix before it; or the same kind of defect in each of the last three
    rounds, each time `again` the one before. Three defects that only share a wide name can look like the second sign: what
    the kind is called decides, and the fix looks at that first (references/fix-rounds.md)."""
    if len(rounds) < 2:
        return "first round", ""
    if len(rounds) >= 3 and all(r and all(p["from"] == LAST_FIX for p in r) for r in rounds[-2:]):
        return "going round", "what held the last two rounds came from the fix before each of them"
    if len(rounds) >= 3:
        same = [(path_of(x), path_of(y), path_of(z), z["kind"].casefold())
                for x in rounds[-3] for y in rounds[-2] if again(x, y) for z in rounds[-1] if again(y, z)]
        if same:   # the fewest files: a defect that is still in its own file did not move to another one
            *paths, kind = min(same, key=lambda found: (len(set(found[:3])), found))
            files = ", then ".join(f"`./{path}`" for path, _ in itertools.groupby(paths))
            return "going round", f"{kind} in {files} in each of the last three rounds"
    return "no loop seen", ""


def size(cwd, base, head, without=(":(exclude)openspec/changes",)):
    """(files, added, deleted) of the change, without openspec/changes: an archived change never gets smaller."""
    rows = [l.split("\t") for l in git(cwd, "diff", "--numstat", base, head, "--", ".", *without).splitlines()]
    return len(rows), sum(int(r[0]) for r in rows if r[0].isdigit()), sum(int(r[1]) for r in rows if r[1].isdigit())


def size_line(cwd, base, head, last):
    files, added, deleted = size(cwd, base, head)
    line = f"Size of the change: {files} files, +{added} -{deleted}"
    if last:
        _, a, d = size(cwd, last["base"], last["head"])
        grew = added + deleted - a - d
        line += f" (last round: +{a} -{d}; " + ("it grew: a fix that adds a mechanism adds something to review" if grew > 0
                                                else "it did not grow") + ")"
    return line


def only_other_seats(source):
    """Whether the Source cell of a row names reviewers and nothing else, and not the one for security."""
    names = set(re.split(r"[^\w-]+", source.casefold())) - {"", "agents"}
    return bool(names) and names <= set(reviewrules.SEATS) - {"security"}


def small_fix(cwd, history, asked):
    """(the last full round, "") when what changed since then is a small fix, so that fewer reviewers are enough; else
    (None, the first condition that does not hold). A closed list (#578): what is not known does not hold. Always counted from
    the last FULL round, so small fixes add up, and every line was read by a full round or is in what changed since then.
    `cwd`: the top of the checkout. `asked`: the digest of what this round was asked for."""
    base, head, rounds = history["base"], history["head"], history["rounds"]
    if base == head:
        return None, "the change is not a range of commits"
    if history.get("unread"):
        return None, history["unread"]
    at = [k for k, r in enumerate(rounds) if r["full"]]
    if not at:
        return None, "no earlier report says that a full round was complete"
    since = rounds[at[-1]]
    if any(when >= since["at"] for when in history["left_out"]):
        return None, "a report after that round was replaced, or is not about an earlier commit of this change"
    if since["base"] != base:
        return None, "the change starts at another commit than in that round"
    if git(cwd, "rev-list", "--merges", f"{since['head']}..{head}"):
        return None, "there is a merge since that round"
    new, whole = sum(size(cwd, since["head"], head, ())[1:]), sum(size(cwd, base, head)[1:])   # new: of every file
    if new > SMALL_LINES:
        return None, f"{new} lines changed since that round, more than {SMALL_LINES}"
    if new * SMALL_PART > whole:
        return None, f"{new} lines changed since that round, more than one in {SMALL_PART} of the {whole} of the whole change"
    if not any(x["action"] in ("Blocking", "In-scope fix") for x in rounds[-1]["rows"]):
        return None, "the last report has no row to fix"
    rows = [x for k, r in enumerate(rounds) if k >= at[-1] or r["at"] >= since["at"] for x in r["rows"]]
    if any(x["severity"] in ("CRITICAL", "P0") for x in rows):
        return None, "that round or a later one has a CRITICAL or P0 row"
    if not all(x["severity"] in LOW or only_other_seats(x["source"]) for x in rows):   # whatever the coordinator made of it
        return None, ("that round or a later one has a row above LOW from the security reviewer, or one whose source is not only "
                      "names of reviewers")
    if rounds[-1]["loop"] not in ("first round", "no loop seen"):
        return None, f"the last round says: {rounds[-1]['loop']}" if rounds[-1]["loop"] else "the last round says nothing about a loop"
    if not asked or since["full"] != asked:
        return None, "the requirements and the decisions are not those of that round"
    return since, ""


def section(cwd, history, rows, places, base, head):
    """The lines of this round's `Rounds so far` section. What a later round compares, the place and the kind, stands in a code
    span: GitHub draws everything else as Markdown, and `__init__.py` would come back as another name (#981)."""
    rounds = history.get("rounds") or []
    last = rounds[-1] if rounds else None
    own = locate(cwd, rows, places, base, head, last["head"] if last else None)
    every = with_gone(cwd, rounds, head) + [own]
    out = [TITLE, "", size_line(cwd, base, head, last), "", "| " + " | ".join(COLUMNS) + " |", "|" + "---|" * len(COLUMNS)]
    for k, found in enumerate(every, 1):
        held = to_fix(rounds[k - 1]["rows"]) if k <= len(rounds) else own
        out += [f"| {k} | {p['row']} | {p['where'] if p['where'] == 'none' else '`./' + p['where'] + '`'} | `{p['kind']}` | {p['from']} |"
                for p in found] or [f"| {k} | - | {'not recorded' if held else 'nothing to fix'} | - | - |"]
    gaps = [k for k, r in enumerate(rounds, 1) if k > len(every) - 3 and to_fix(r["rows"]) and not r["places"]]
    unread = history.get("unread") or (f"the report of round {gaps[-1]} does not say where its findings are" if gaps else "")
    state, why = ("not checked", unread) if unread else convergence(every)
    return out + ["", f"Convergence: {state}{f' ({why})' if why else ''}"]


def without_section(text):
    """The report without an earlier `Rounds so far` section (up to the next heading)."""
    lines, out, inside = text.split("\n"), [], False
    for line in lines:
        if line == TITLE:
            inside = True
            while out and not out[-1].strip():
                out.pop()
        elif inside and line.startswith("#"):
            inside = False
            out.append("")
        if not inside:
            out.append(line)
    return "\n".join(out)

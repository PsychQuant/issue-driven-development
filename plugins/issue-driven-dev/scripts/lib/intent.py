"""intent.py — was the run's intent confirmed, and did anyone else get involved? (#392)

Split out of close-stage.py (r5: the helper passed 800 lines). The close stage
merges without a person only when both answers allow it; each check raises
Stop with the reason. Threat model (decision 6568180861): the orchestrator can
be wrong, not deceptive.
"""

import os
import re

import clarity
import commentauthor
import diagnosis
import rendered
from ghread import (Stop, TRUSTED, Unread, can_write, comment_editor, connection, entry_count, first_line, gh_json, html_root, issue_comments,
                    in_window, iso, latest_diagnosis, run_cmd, ts)

SCRIPTS = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Reason literals of the structured records an unattended run leaves when it
# takes a decision a person would otherwise confirm (rules/append-vs-modify.md
# § Reason pattern registry). Matched only as a record's `- **Reason**:` line in
# the latest Diagnosis, outside code fences, so prose that names them does not count.
OPEN_STATUSES = clarity.OPEN
INTENT_SKIP_REASONS = ("unattended-auto-Step-3.4-layerV-deferred", "unattended-auto-Step-4-choice-default")
REASON_LINE_RE = re.compile(r"^Reason\s*[:：]")
DECISION_HEAD_RE = re.compile(r"^#{1,6}[ \t]*(?:\U0001F3AF[ \t]*)?Decision\b")
ORIGINAL_RE = re.compile(r"(?m)^>[ \t]*\*\*Original")


# One reading of the events of an issue's timeline (#571). The close stage (issue_meta, check_others) and rest mode
# (rest-queue.py, through last_releases) ask GitHub for an event with the selection below and take its account with
# event_account: a second reading of either lives nowhere else.
EVENT_ACTOR = "createdAt actor{login __typename}"
EVENT_FIELDS = {   # GraphQL item type → (the type name of its nodes, what is selected of one)
    "COMMENT_DELETED_EVENT": ("CommentDeletedEvent", "createdAt deletedCommentAuthor{login}"),
    "LABELED_EVENT": ("LabeledEvent", EVENT_ACTOR),
    "UNLABELED_EVENT": ("UnlabeledEvent", EVENT_ACTOR + " label{name}"),
    "RENAMED_TITLE_EVENT": ("RenamedTitleEvent", EVENT_ACTOR),
    "CLOSED_EVENT": ("ClosedEvent", EVENT_ACTOR),
    "REOPENED_EVENT": ("ReopenedEvent", EVENT_ACTOR),
}
RELEASE_EVENTS = ("UNLABELED_EVENT", "REOPENED_EVENT")   # what can turn an issue that is held back into one a rest run takes


def timeline_selection(item_types):
    """The GraphQL selection of the newest 100 events of these types of an issue, with the count that says whether
    there are more (ghread.entry_count)."""
    return ("timelineItems(last:100,itemTypes:[%s]){totalCount filteredCount nodes{__typename%s}}"
            % (",".join(item_types), "".join(" ... on %s{%s}" % EVENT_FIELDS[t] for t in item_types)))


def event_account(event):
    """(login, is a bot) of the account that set off a timeline event; the login is None when GitHub returns no account."""
    actor = event.get("actor") or {}
    return actor.get("login"), actor.get("__typename") == "Bot"


def last_releases(issue, labels):
    """[(login, is a bot)]: the account of the newest removal of each label of `labels` (given in lower case; a
    label's name is compared without regard to letter case) and the account of the newest reopening, from the
    `timelineItems` of an issue read with timeline_selection(RELEASE_EVENTS). An issue without such an event gives [].

    None when that cannot be said of this issue: GitHub has more such events than the read returned, an event of the
    read cannot be read (GitHub returns it as nothing, or it has no label name), one of the events that count has no
    time, or the newest event of a kind has no account. An older event of a kind without an account does not count once
    a newer one of that kind has its account (PR #854 review): a person with write access can release the issue again.
    The newest event is the one with the latest time, whatever the order of the nodes; of two with the same time, the
    later node."""
    conn = issue.get("timelineItems") or {}
    nodes = conn.get("nodes") or []
    if entry_count(conn, "timelineItems", "the issue's timeline") > len(nodes):
        return None
    newest = {}
    for event in nodes:
        if not isinstance(event, dict):   # an event GitHub returns as nothing: whether it released the issue is not known
            return None
        kind = event.get("__typename")
        if kind == "ReopenedEvent":
            what = "reopened"
        elif kind == "UnlabeledEvent":
            name = (event.get("label") or {}).get("name")
            if not isinstance(name, str):
                return None
            if name.lower() not in labels:
                continue
            what = "label " + name.lower()
        else:   # not an event the selection asks for: the answer is not the one this reading knows
            return None
        at = ts(event.get("createdAt"))
        if not at:   # without its time it cannot be put in order
            return None
        login, bot = event_account(event)
        if what not in newest or at >= newest[what][0]:
            newest[what] = (at, login, bot)
    if any(not isinstance(login, str) or not login for _, login, _ in newest.values()):
        return None   # the newest event of a kind has no account
    return [(login, bot) for _, login, bot in newest.values()]


def issue_meta(repo, n):
    """Author, body edits and events of the issue, in one GraphQL read. When it has more events than that read returns,
    a second one asks for the deleted comments alone (`deletions`, a `timelineItems` of its own): check_others looks for
    them over a longer time than for the rest, and labels must not push them out of the newest 100 (#350)."""
    owner, name = repo.split("/", 1)
    q = ("query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){issue(number:$n)"
         "{state author{login} editor{login} lastEditedAt userContentEdits(first:100){totalCount nodes{editedAt editor{login __typename}}}"
         " " + timeline_selection(("COMMENT_DELETED_EVENT", "LABELED_EVENT", "UNLABELED_EVENT", "RENAMED_TITLE_EVENT",
                                   "CLOSED_EVENT", "REOPENED_EVENT")) + "}}}")
    data = gh_json(["api", "graphql", "-f", f"query={q}", "-f", f"o={owner}", "-f", f"r={name}", "-F", f"n={n}"],
                   "the issue's author, edits and deleted comments")
    issue = ((data.get("data") or {}).get("repository") or {}).get("issue")
    if not isinstance(issue, dict):
        raise Unread("could not read the issue's author, edits and deleted comments — not merging")
    conn = issue.get("timelineItems") or {}
    if (conn.get("filteredCount") or 0) > len(conn.get("nodes") or []):   # an answer without the count: connection stops on it
        q = ("query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){issue(number:$n){"
             + timeline_selection(("COMMENT_DELETED_EVENT",)) + "}}}")
        data = gh_json(["api", "graphql", "-f", f"query={q}", "-f", f"o={owner}", "-f", f"r={name}", "-F", f"n={n}"],
                       "the issue's deleted comments")
        issue["deletions"] = ((data.get("data") or {}).get("repository") or {}).get("issue")
        if not isinstance(issue["deletions"], dict):
            raise Unread("could not read the issue's deleted comments — not merging")
    return issue


def check_meeting(comments):
    body = latest_diagnosis(comments)
    rc, out, err = run_cmd(["bash", "-c", '. "$1/lib/actionability.sh" && idd_diagnosis_type "$2"', "_", SCRIPTS, body])
    if rc != 0:
        raise Stop("could not re-read the Diagnosis type")
    if out.strip() == "meeting":
        raise Stop("the latest trusted Diagnosis records type meeting — meeting issues are never merged or pushed")


def body_was_edited(meta):
    """True when anything GitHub returned says the issue text was edited (#565).

    Three signs, any one is enough: a last editor, a time of a last edit, or
    an entry in the edit history. An answer that carries none of them (an old
    fixture, a body nobody edited) reads as never edited.
    """
    edits = meta.get("userContentEdits")
    edits = edits if isinstance(edits, dict) else {}
    return bool(meta.get("editor") or meta.get("lastEditedAt") or edits.get("totalCount") or edits.get("nodes"))


def check_issue_authors(repo, meta):
    """The issue's author and the last editor of its body must be able to write.

    The issue text is what implement builds and verify checks against; on a
    public repo anyone can open one, and an author can edit it after a
    maintainer read it. Without a person merging, that text must come from
    someone who could have pushed the change anyway (#392 verify r2 #4).

    GitHub returns no editor both for a body nobody edited and for one edited
    by an account it cannot return. A body that was edited with no editor to
    check stops the run, the same rule rest mode applies (#478 fix round 1, #565).
    """
    author = (meta.get("author") or {}).get("login")
    editor = (meta.get("editor") or {}).get("login")
    if not author:
        raise Stop("could not read the issue's author — not merging")
    if not editor and body_was_edited(meta):
        raise Stop("the issue text was edited and GitHub returns no account for its last editor — "
                   "a person reviews and merges this one")
    for role, login in (("author", author), ("last editor", editor)):
        if login and not can_write(repo, login):
            raise Stop(f"the issue's {role} {login} has no write access — a person reviews and merges this one")


def outsider(repo, n, commenters=True):
    """Why the text of issue n is not taken without a person, or '' (#457): its author, the last editor of its body and, with
    `commenters`, everybody who commented have to be able to write. It is the rule by which rest mode leaves an issue out
    (class outsider, scripts/rest-queue.py); bots are exempt among the commenters. What cannot be read is a reason too."""
    def writes(login):
        try:
            return can_write(repo, login)
        except Stop as exc:
            if "HTTP 404" in str(exc):   # not a collaborator GitHub knows
                return False
            raise
    try:
        meta = issue_meta(repo, n)
        author, editor = ((meta.get(k) or {}).get("login") for k in ("author", "editor"))
        if not author or (not editor and body_was_edited(meta)):
            return f"GitHub does not name its {'last editor' if author else 'author'}"
        who = [("author", author), ("last editor", editor)]
        if commenters:
            who += [("commenter", c.get("login") or "") for c in issue_comments(repo, n) if c.get("type") != "Bot"]
        for role, login in who:
            if role == "commenter" and not login:
                return "GitHub does not name an account that commented on it"
            if login and not writes(login):
                return f"its {role} {login} has no write access"
    except Stop as exc:
        return f"who wrote it could not be read: {exc}"
    return ""


def trusted_diagnoses(comments, operator):
    """The trusted Diagnosis comments that are still on the issue (lib/diagnosis.py), in the order of `comments`.
    `operator`: as in commentauthor.Rule."""
    rule = commentauthor.Rule(operator)
    return [c for c in comments if diagnosis.is_diagnosis(c.get("body")) and rule.counts(c)]


def posted_at(comment):
    """When a Diagnosis was posted, in seconds."""
    at = ts(comment.get("created_at"))
    if not at:
        raise Unread("could not read when the Diagnosis was posted")
    return at


def newest_diagnosis(comments, operator):
    """(when it was posted in seconds, its id) of the newest trusted Diagnosis, or None without one."""
    found = trusted_diagnoses(comments, operator)
    return (posted_at(found[-1]), found[-1].get("id")) if found else None


def first_diagnosis(comments, operator):
    """When the earliest trusted Diagnosis that is still on the issue was posted, in seconds, or None without one."""
    return min((posted_at(c) for c in trusted_diagnoses(comments, operator)), default=None)


def check_others(me, since, comments, meta, when="after the run started", known=None):
    """Nobody but this account touched the issue after the run began (#392 verify r4 #4, #48).

    The run read the issue when it started; what arrives later is intent the
    run never read: a new or edited comment (an objection, a scope change), an
    edit to the issue text, or a comment deleted after diagnose had read it
    (an outsider can post an instruction and delete it once the Diagnosis
    notification arrives). Any of these means a person is involved, so the run
    stays at verified. Bots are exempt: a repo admin installed them. This
    account's own comments are the run's, and cannot be told apart from a
    person typing as this account (a known limit).

    A run can go by a Diagnosis that is older than itself (#350, scripts/diagnosis-resume.py), and idd-diagnose reads every
    comment, the earlier Diagnoses included. For a deleted comment, and for nothing else, the window therefore begins at the
    earliest trusted Diagnosis still on the issue when that is older than `since`: it may have been written from the
    comment, a later one from it, and the comment is not there any more for anyone to see. The price: a deletion of long ago
    stops the merge also when the issue was diagnosed in full since. It is asked here, where every merge and push asks
    right before it lands, and not before the run began: no deletion falls in between.

    For a pull request the run did not open (#940, lib/openpr.py) `since` is earlier than the run, `when` says what it is
    in the reason, and `known` is the id of the Diagnosis it begins with: that one was read, only an edit of it is new.
    """
    for c in comments:
        login = c.get("login") or "an unknown account"
        if login == me or c.get("type") == "Bot":   # bots: installed by a repo admin (also exempt in check_intent)
            continue
        posted = in_window(c.get("created_at"), since)
        edited = c.get("updated_at") is not None and in_window(c.get("updated_at"), since)
        if known is not None and c.get("id") == known:
            posted, edited = False, edited and c.get("updated_at") != c.get("created_at")
        # The run itself rewrites the dashboard comment, whoever posted it (r6 #39): one that opens with the marker and
        # was edited last by this account. A teammate's own edit of it is theirs (#481 r7 #35, #40).
        if edited and not posted and (c.get("body") or "").lstrip("\ufeff \t\r\n").startswith("<!-- idd:dashboard -->") \
                and comment_editor(c) == me:
            continue
        if posted or edited:
            raise Stop(f"{login} commented on the issue (or edited a comment) {when} — "
                       "intent the run never read; a person reviews and merges this one")
    if meta.get("state") != "OPEN":
        raise Stop(f"the issue is {meta.get('state') or 'not readable'} — someone closed it during the run; not merging")
    edits = connection(meta, "userContentEdits", since, "editedAt", "the issue's edit history")
    for e in edits:
        who = (e.get("editor") or {}).get("login")
        if who != me and (e.get("editor") or {}).get("__typename") != "Bot" and in_window(e.get("editedAt"), since):
            raise Stop(f"{who or 'an unknown account'} edited the issue text {when} — "
                       "a person reviews and merges this one")
    first = first_diagnosis(comments, me)
    read_since = since if first is None else min(since, first)
    for d in connection(meta.get("deletions") or meta, "timelineItems", read_since, "createdAt", "the issue's timeline"):
        if d.get("__typename") != "CommentDeletedEvent":
            continue
        who = (d.get("deletedCommentAuthor") or {}).get("login")
        if who != me and in_window(d.get("createdAt"), read_since):
            if in_window(d.get("createdAt"), since):
                raise Stop(f"a comment by {who or 'an unknown account'} was deleted {when} — "
                           "the run may have read it; a person reviews and merges this one")
            raise Stop(f"a comment by {who or 'an unknown account'} was deleted on {iso(ts(d.get('createdAt')))[:10]}, after the "
                       f"earliest Diagnosis still on the issue was posted ({iso(first)[:10]}) — that Diagnosis may have been "
                       "written from it, and a later one reads the earlier; a person reviews and merges this one")
    for d in connection(meta, "timelineItems", since, "createdAt", "the issue's timeline"):
        if d.get("__typename") == "CommentDeletedEvent" or not in_window(d.get("createdAt"), since):
            continue
        login, bot = event_account(d)
        if login != me and not bot:
            what = {"LabeledEvent": "labelled", "UnlabeledEvent": "unlabelled", "RenamedTitleEvent": "retitled",
                    "ClosedEvent": "closed", "ReopenedEvent": "reopened"}.get(d.get("__typename"), "changed")
            raise Stop(f"{login or 'an unknown account'} {what} the issue {when} (r5 #6) — "
                       "a person reviews and merges this one")


def _decision_parts(comment):
    """(opens with the Decision heading, has a `> **Original` line) — leading HTML comments aside."""
    body = comment.get("body") or ""
    lines = [l for l in body.lstrip("\ufeff").splitlines() if l.strip() and not l.strip().startswith("<!--")]
    return bool(lines and DECISION_HEAD_RE.match(lines[0].strip())), bool(ORIGINAL_RE.search(body))


def is_decision(comment):
    """A Decision comment opens with the heading (leading HTML comments aside) and quotes what a person said (r6 #15, #19)."""
    head, original = _decision_parts(comment)
    return head and original


def is_heading_only_decision(comment):
    """Opens with the Decision heading but has no `> **Original` line, so is_decision says no (#605).

    Only used to word a stop: a hand-written Decision that quotes the person
    without that line does not answer a record, and the reader should not have
    to open this file to learn why."""
    head, original = _decision_parts(comment)
    return head and not original


def reason_records(comment):
    """Registry literals of the `- **Reason**: <literal>` lines GitHub shows in a comment (code blocks excluded)."""
    out = []
    for _, run, _ in rendered.lines(html_root(comment.get("body_html"), comment.get("body"))):
        text = rendered.line_text(run)   # any line labelled Reason naming a literal: format drift still counts (r6 #12, #16)
        if REASON_LINE_RE.match(text):
            out.extend(lit for lit in INTENT_SKIP_REASONS if lit in text)
    return out


def has_corrections(comment):
    """The comment shows a Proposed Corrections section with content, at any heading level and inside any container."""
    root = html_root(comment.get("body_html"), comment.get("body"))
    for section in rendered.sections(root, "proposed corrections", max_level=6, ignore_case=True, deep=True):
        for table in rendered.tables(section):
            if any(not head and any(cells) for head, cells in rendered.table_rows(table)):
                return True
        if not rendered.tables(section) and any(rendered.norm(rendered.text_of(n)) for n in section):
            return True   # a section GitHub did not draw as a table (r6 #16, #26)
    return False


def open_clarity_rows(issue):
    """The text of every open clarity question the issue body shows: table rows in document order, then the
    rows GitHub did not draw as a table.

    Read wherever GitHub shows it, without looking at the heading above it (r7 #2: a block inside a details
    element, under a level-4 heading or in a quote was missed while the check went through top-level
    `Clarity Surface` headings). Open means:
    - in a table with a `Status` header: a row whose Status cell starts with `surfaced` or `deferred`
      (a note after the word, as in `deferred (see retry hint)`, does not close it);
    - in a table without one: a row with a cell that is exactly `surfaced` or `deferred`;
    - outside any table: a line with pipes GitHub did not draw as a table whose cell starts with one of them.
    A resolved row keeps its Reason and may quote the words in other cells, so only the status decides.
    Under a Clarity Surface heading the rule is the one of the diagnosis gate (scripts/clarity-gate.py, #835): a row
    whose Status is not one of the five values is open as well, and so is every row of the block's first table when it
    has no Status column. Elsewhere it is not: a table of progress has a Status column too.
    """
    root = html_root(issue.get("body_html"), issue.get("body"))
    found = []
    strict, unjudged = set(), set()
    for section in rendered.sections(root, "clarity surface", max_level=6, ignore_case=True, deep=True):
        headed = [t for t in rendered.tables(section) if (rendered.table_rows(t) or [(False, [])])[0][0]]
        strict.update(id(t) for t in headed)
        if headed and "status" not in [c.strip().lower() for c in rendered.table_rows(headed[0])[0][1]]:
            unjudged.add(id(headed[0]))
    for table in rendered.tables([root]):
        rows = rendered.table_rows(table)
        header = [c.strip().lower() for c in rows[0][1]] if rows and rows[0][0] else []
        status = header.index("status") if "status" in header else None
        for head, cells in rows:
            if head:
                continue
            if status is not None:
                cell = cells[status].strip() if status < len(cells) else ""
                if cell.lower().startswith(OPEN_STATUSES) or (id(table) in strict and clarity.value_of(cell) is None):
                    found.append(" | ".join(cells))
            elif id(table) in unjudged:
                found.append(" | ".join(cells))
            elif any(cell.strip().lower() in OPEN_STATUSES for cell in cells):
                found.append(" | ".join(cells))
    for el, run, _ in rendered.lines(root):
        if el.tag in ("td", "th"):
            continue
        for text in rendered.raw_line_texts(run):
            if "|" in text and any(cell.strip().lower().startswith(OPEN_STATUSES) for cell in text.split("|")):
                found.append(text)
    return found


PREMISE_LINE = re.compile(r"^- \*\*Premise\*\*: ([1-6]) (?:—|--|-) (\S.*)$")
PREMISE_STOPS = 4   # 1-3: the premise holds; 4-6: it cannot be confirmed, or it no longer holds (idd-diagnose Step 2.5)


def premise(comments):
    """(score, reason) that the newest trusted Diagnosis gives for whether the premise of the issue still holds (#673), or
    None when it gives none that can be read: exactly one `### Premise` section outside a code fence, whose first line
    with text is `- **Premise**: <1-6> — <reason>`. An HTML comment that begins its line is not read: GitHub does not
    draw it (#761). The score is the model's judgment, made when it diagnosed the issue; this only reads it."""
    sections, fence, inside, hidden = [], "", False, False
    for line in latest_diagnosis(comments).replace("\r\n", "\n").split("\n"):
        mark = re.match(r"^ {0,3}(`{3,}|~{3,})", line)
        if fence:
            if mark and mark.group(1)[0] == fence[0] and len(mark.group(1)) >= len(fence) and not line.strip().strip(fence[0]):
                fence = ""
            continue
        if hidden or re.match(r"^ {0,3}<!--", line):   # CommonMark: to the end of the line with -->, or of the text
            hidden = "-->" not in line
            continue
        if mark and not (mark.group(1)[0] == "`" and "`" in line[mark.end():]):   # "```x``` is text" opens no code block
            fence = mark.group(1)
            if inside:
                sections[-1].append(line)   # the section begins with a code block, not with the score
            continue
        if re.match(r"^ {0,3}#{1,3}([ \t]|$)", line):   # up to three spaces: GitHub draws it as a heading all the same
            inside = re.fullmatch(r"###\s+Premise(\s+#+)?", line.strip()) is not None   # any run of white space
            if inside:
                sections.append([])
        elif inside and line.strip():
            sections[-1].append(line.rstrip())   # not stripped in front: an indented line is code
    if len(sections) != 1 or not sections[0]:
        return None
    found = PREMISE_LINE.match(sections[0][0])
    return (int(found.group(1)), found.group(2)) if found else None


def check_premise(comments):
    """Before the merge of an issue of a rest run: its newest trusted Diagnosis says that its premise still holds. The second
    look at what rest-queue.py recheck reads before the implementation: the merge is the step that is not taken back."""
    said = premise(comments)
    if said is None:
        raise Stop("the Diagnosis does not say whether the premise of the issue still holds (### Premise) — a rest run does "
                   "not merge it; a person decides")
    if said[0] >= PREMISE_STOPS:
        raise Stop(f"the premise of the issue may no longer hold ({said[0]} of 6: {said[1][:200]}) — a rest run does not "
                   "merge it; a person decides")


def open_clarity_row(issue):
    """The first of open_clarity_rows, or None: what the close stage stops on (#478 added the list for
    /idd-all's rest mode, which reports every open question; the two read the body the same way)."""
    rows = open_clarity_rows(issue)
    return rows[0] if rows else None


def check_intent(repo, n, st, comments, issue, epic=False):
    """Merge without a person only when the intent was confirmed (#392 decisions 6566557673, 6567272352, 6568180861,
    and of 2026-11-10: 6761657951, 6761899504). Returns the number of comments whose Proposed Corrections nobody answered.

    Threat model (decision 6568180861): the orchestrator can be wrong, not
    deceptive. An unattended run takes some decisions a person would
    otherwise confirm; each shows in the run's own state or leaves a record.
    Everything is read from GitHub's rendering, so code blocks and quotes a
    person does not read as content are not read here either (r5 #12).
    - every comment comes from someone with write access (comments and their
      attachments steer diagnose and implement); bots are exempt, as in
      check_others (r5 #19);
    - the issue body shows no open clarity question (open_clarity_row);
    - the Diagnosis Phase 2 routed on has a readable tier. Which tier does not
      matter: since the decision of 2026-11-10 an unattended run that
      implemented a Plan, Spectra or SDD-warranted issue merges like any other;
    - no comment carries a skipped-confirmation record (`- **Reason**:` line
      with a Layer V deferral or choice-first default literal) that no later
      Decision comment answered — any comment, not only the latest Diagnosis,
      so a record posted as its own comment or an unattended re-diagnosis does
      not hide it (r5 #7, #18, #20);
    Proposed Corrections nobody answered do not stop the stage (decision of
    2026-11-10); the comments that list them after the latest Decision are
    counted and returned, and the run report says they were not applied.
    The Stage 1 strategy confirmation an unattended diagnose performs itself
    counts as attention, not as a skipped confirmation (decision 6568180861).
    `epic`: the issue only lists the ones that were solved (#457). Nobody diagnosed it, so no tier is asked for.
    """
    for c in comments:
        login = c.get("login") or ""
        if c.get("type") == "Bot":
            continue
        if not login or not can_write(repo, login):
            raise Stop(f"a comment on the issue is by {login or 'an unknown account'}, who has no write access — "
                       "intent not confirmed; a person reviews and merges this one")
    row = open_clarity_row(issue)
    if row is not None:
        raise Stop(f"the issue has an open question (a clarity row still surfaced or deferred: {row[:80]}) — intent not "
                   "confirmed; a person reviews and merges this one")
    if not epic:
        diag = latest_diagnosis(comments)
        if not diag:
            raise Stop("no trusted Diagnosis on the issue — intent not confirmed")
        rc, out, err = run_cmd(["bash", "-c", '. "$1/lib/actionability.sh" && idd_parse_complexity "$2"', "_", SCRIPTS, diag])
        tier = out.strip() if rc == 0 else ""
        if not tier:
            raise Stop("the latest Diagnosis has no readable Complexity tier — intent not confirmed")
    decided = max([ts(c.get("created_at")) for c in comments
                   if c.get("type") != "Bot" and is_decision(c)]
                  or [0])
    unanswered = 0
    for c in comments:
        if c.get("type") == "Bot" or ts(c.get("created_at")) <= decided:
            continue
        found = reason_records(c)
        if found:
            # The rule is unchanged: only is_decision() answers a record. The hint names later comments that
            # look like a Decision and are not one, so the reader knows it is the format, not a missing decision (#605).
            near = [str(d.get("id") or "?") for d in comments
                    if d is not c and d.get("type") != "Bot" and ts(d.get("created_at")) >= ts(c.get("created_at"))
                    and is_heading_only_decision(d)]
            hint = ""
            if near:
                hint = (f" (comment {', '.join(near)} after it opens with a Decision heading but has no `> **Original**` "
                        "quote line, so it does not count as a Decision; add that line as in idd-comment's decision template)")
            raise Stop(f"a comment records a skipped confirmation ({found[0]}) that no later Decision answered{hint} — "
                       "a person reviews and merges this one")
        if has_corrections(c):
            unanswered += 1
    return unanswered


def check_pr_people(repo, pr, me, bots_ask=False):
    """The PR is this account's, not a draft, and nobody else touched it (r4 #15, #22; r5 #2, #16, #33).

    The run itself never comments on, reviews, labels or edits its PR (verify
    runs in branch mode and posts on the issue), so any comment or review
    there — an objection, CHANGES_REQUESTED, a PR-mode verify report — or a
    label, title or body change by another account came from a person. Bots are
    exempt; with `bots_ask` (a pull request the run did not open, #940) a review
    of a bot that asks for changes, and was not dismissed, counts.
    """
    owner, name = repo.split("/", 1)
    actor = "createdAt actor{login __typename}"
    q = ("query($o:String!,$r:String!,$p:Int!){repository(owner:$o,name:$r){pullRequest(number:$p){isDraft reviewDecision "
         "author{login} reviews(last:100){totalCount nodes{author{login __typename} state}} "
         "comments(last:100){totalCount nodes{author{login __typename}}} "
         "userContentEdits(first:100){totalCount nodes{editor{login}}} "
         "timelineItems(last:100,itemTypes:[LABELED_EVENT,UNLABELED_EVENT,RENAMED_TITLE_EVENT,CONVERT_TO_DRAFT_EVENT,"
         "CLOSED_EVENT,REOPENED_EVENT]){totalCount filteredCount nodes{__typename"
         f" ... on LabeledEvent{{{actor}}} ... on UnlabeledEvent{{{actor}}} ... on RenamedTitleEvent{{{actor}}}"
         f" ... on ConvertToDraftEvent{{{actor}}} ... on ClosedEvent{{{actor}}} ... on ReopenedEvent{{{actor}}}}}}}}}}}}}")
    data = gh_json(["api", "graphql", "-f", f"query={q}", "-f", f"o={owner}", "-f", f"r={name}", "-F", f"p={pr}"],
                   f"the reviews and comments of PR #{pr}")
    view = ((data.get("data") or {}).get("repository") or {}).get("pullRequest")
    if not isinstance(view, dict):
        raise Unread(f"could not read the reviews and comments of PR #{pr} — not merging")
    author = (view.get("author") or {}).get("login")
    if author != me:
        raise Stop(f"PR #{pr} was opened by {author or 'an unknown account'}, not by this account — not merging someone else's PR")
    if view.get("isDraft"):
        raise Stop(f"PR #{pr} is a draft — not merging")
    if view.get("reviewDecision") == "CHANGES_REQUESTED":
        raise Stop(f"PR #{pr} has changes requested — a person reviews and merges this one")
    for kind in ("reviews", "comments", "userContentEdits", "timelineItems"):
        conn = view.get(kind) or {}
        nodes = conn.get("nodes") or []
        if entry_count(conn, kind, f"PR #{pr}'s timeline") > len(nodes):
            raise Stop(f"PR #{pr} has more {kind} than one read returns — not merging; a person reviews this one")
        for node in nodes:
            who = node.get("author") or node.get("actor") or node.get("editor") or {}
            if kind == "userContentEdits":
                if who.get("login") != me:
                    raise Stop(f"{who.get('login') or 'an unknown account'} edited PR #{pr}'s description — "
                               "a person is involved; they merge this one")
                continue
            if bots_ask and kind == "reviews" and node.get("state") == "CHANGES_REQUESTED":
                raise Stop(f"PR #{pr} has a review by {who.get('login') or 'an unknown account'} that asks for changes — "
                           "a person reviews and merges this one")
            if who.get("__typename") == "Bot" or (kind == "timelineItems" and who.get("login") == me):
                continue
            who_name = who.get("login") or "an unknown account"
            if kind in ("reviews", "comments"):
                raise Stop(f"PR #{pr} has a {kind[:-1]} by {who_name} — a person is involved; they merge this one")
            what = {"LabeledEvent": "labelled", "UnlabeledEvent": "unlabelled", "RenamedTitleEvent": "retitled",
                    "ConvertToDraftEvent": "turned to draft", "ClosedEvent": "closed",
                    "ReopenedEvent": "reopened"}.get(node.get("__typename"), "changed")
            raise Stop(f"{who_name} {what} PR #{pr} — a person is involved; they merge this one")

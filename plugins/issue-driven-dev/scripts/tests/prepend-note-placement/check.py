"""The checks of the prepend-note-placement suite. Prints `ok|bad<TAB>what<TAB>detail` per check."""
import datetime
import importlib.util
import json
import os
import subprocess
import sys

PLUGIN, WORK = sys.argv[1:3]
SCRIPTS = os.path.join(PLUGIN, "scripts")
sys.path.insert(0, os.path.join(SCRIPTS, "lib"))
sys.dont_write_bytecode = True


def module(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(SCRIPTS, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


edit, stage = module("idd-edit-helper"), module("close-stage")
import ghread   # noqa: E402
import intent   # noqa: E402

TODAY = datetime.date.today().isoformat()
NOTE = f"> ⚠️ **Edit {TODAY}**: see the newer comment"


def check(what, ok, detail=""):
    print("\t".join(["ok" if ok else "bad", what, "" if ok else repr(detail)[:300]]))


def noted(body, reason="see the newer comment"):
    empty = os.path.join(WORK, "empty")
    open(empty, "w").close()
    meta = {"mode": "--prepend-note", "scope": "", "section": "", "reason": reason, "override": "false"}
    why, text = edit._edit_compose(meta, body, empty, empty, WORK)
    assert why is None, why
    return text


def as_file(*bodies):
    path = os.path.join(WORK, "comments.json")
    with open(path, "w", encoding="utf-8") as fh:
        json.dump([{"id": i + 1, "body": b, "author_association": "OWNER", "assoc": "OWNER", "login": "me",
                    "user": {"login": "me"}, "created_at": f"2026-12-01T00:00:0{i}Z", "updated_at": f"2026-12-01T00:00:0{i}Z",
                    "html_url": "https://github.com/o/r/issues/7#issuecomment-1"} for i, b in enumerate(bodies)], fh)
    return path


# The follow-up ledger asks GitHub whether a comment's author can write (#771); this stand-in says that `me` can,
# and refuses every other call.
GH_BIN = os.path.join(WORK, "gh-bin")
os.makedirs(GH_BIN, exist_ok=True)
with os.fdopen(os.open(os.path.join(GH_BIN, "gh"), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o755), "w") as _gh:
    _gh.write("""#!/bin/sh
case "$*" in *repos/o/r/collaborators/me/permission*) echo '{"permission": "admin", "role_name": "admin"}' ;; *) exit 1 ;; esac
""")
os.environ["PATH"] = GH_BIN + os.pathsep + os.environ["PATH"]


def run(*argv, stdin=None):
    r = subprocess.run(list(argv), capture_output=True, text=True, input=stdin)
    return r.returncode, r.stdout


def py(script, *argv):
    return run(sys.executable, os.path.join(SCRIPTS, script), *argv)


def comments(body):
    with open(as_file(body), encoding="utf-8") as fh:
        return json.load(fh)


# ── the readers ──
def ic(body):
    return py("spec-change.py", "ic", "--comments", as_file(body))[1].strip() != ""


def declared(body):
    path = os.path.join(WORK, "ic.md")
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(body)
    rc, out = py("spec-change.py", "declared", "--file", path)
    return rc == 0 and "idd-7-x" in out


def plan(body):
    return "idd-7-x" in py("spec-change.py", "plan", "--comments", as_file(body))[1]


def residue(body):
    out = run("jq", "-r", "-f", os.path.join(WORK, "diag.jq"),
              stdin=json.dumps({"comments": [{"createdAt": "2026-12-01T00:00:00Z", "body": body,
                                                  "authorAssociation": "OWNER"}]}))[1]
    return json.loads(out)["body"] == body


def diagnosis_lib(body):
    return ghread.latest_diagnosis(comments(body)) == body


def gate(body):
    sh = '. "$1"; idd_parse_complexity "$2"; idd_diagnosis_type "$2"'
    return run("bash", "-c", sh, "_", os.path.join(SCRIPTS, "lib", "actionability.sh"), body)[1].split() == ["Simple", "bug"]


def verify(body):
    found, _ = stage.latest_report("7", "me", None, comments(body))
    return found is not None and stage.run_report_ids("7", "me", None, comments(body)) == [1]


def closing_audit(body):
    path = os.path.join(WORK, "closed.json")
    with open(path, "w", encoding="utf-8") as fh:
        json.dump([{"number": 7, "title": "t", "state": "CLOSED", "comments": [{"body": body}]}], fh)
    return json.loads(run("bash", os.path.join(SCRIPTS, "check-closed-without-summary.sh"), "--json-file", path,
                          "--issue", "7")[1])["class"]


def closing(body):
    return closing_audit(body) == "compliant"


def confirm(body):
    """confirm-close of the close stage, with GitHub's answers given here."""
    import contextlib
    import io
    state = os.path.join(WORK, "result.json")
    with open(state, "w", encoding="utf-8") as fh:
        json.dump({"status": "merged", "done_at": "2026-11-30T00:00:00Z", "merged_at": "2026-11-30T00:00:00Z"}, fh)
    stage.result_path = lambda cwd, n: state
    stage.gh_json = lambda argv, what: {"state": "CLOSED"}
    stage.session_login = lambda: "me"
    stage.gh_paginated = lambda *a: comments(body)
    stage.cloudsession.is_cloud = lambda: False
    out = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
        return stage.cmd_confirm(["--cwd", WORK, "--repo", "o/r", "--issue", "7"]) == 0


def ledger(body):
    rc, out = py("followup-ledger.py", "read", "--repo", "o/r", "--issue", "7", "--me", "me", "--comments", as_file(body))
    return rc == 0 and json.loads(out)["comment_id"] == 1


def legacy_ledger(body):
    rc, out = py("followup-ledger.py", "read", "--repo", "o/r", "--issue", "7", "--me", "me", "--comments", as_file(body))
    return rc == 0 and json.loads(out)["legacy"] == [91]


def decision(body):
    return intent.is_decision({"body": body})


def meeting(body):
    return py("meeting-deliverable.py", "--comments-file", as_file(body))[0] == 0


def first_line_is(text):   # readers that are prose in a skill: what they look for is the first line
    return lambda body: body.lstrip("\ufeff").split("\n")[0].startswith(text)


DIAG = "## Diagnosis\n\n### Type\nbug\n\n### Complexity\nSimple\n\n### Residue\n- one thing\n"
IC_TAIL = "\n**Spec**: change idd-7-x\n\n### Checklist\n- [x] done\n"
LEDGER = ('<!-- idd:followup-ledger v1 {"rounds":[],"rows":[]} -->\n### Follow-up Findings Filed\n\n'
          "| Finding | Issue |\n| --- | --- |\n")
CASES = [
    ("Implementation Complete, marker first", f"<!-- idd:comment type=implementation-complete -->\n## Implementation Complete\n{IC_TAIL}", [ic, declared]),
    ("Implementation Complete, heading only", f"## Implementation Complete\n{IC_TAIL}", [ic, declared]),
    ("Implementation Complete after a blank line and spaces", f"\n  ## Implementation Complete\n{IC_TAIL}", [ic, declared]),
    ("Implementation Plan", "## Implementation Plan (Plan tier)\n\n**Spec plan**: change idd-7-x\n", [plan]),
    ("Diagnosis", DIAG, [residue, diagnosis_lib, gate]),
    ("Diagnosis with a parenthesis", DIAG.replace("## Diagnosis", "## Diagnosis (re-run)"), [residue, diagnosis_lib, gate]),
    ("a drifted Diagnosis heading", "###🔍 diagnosis\n\n### Residue\n- x\n", [residue]),
    ("Verify report", "## Verify: #7\n\n### Aggregate\n**PASS**\n", [verify]),
    ("Closing Summary", "## Closing Summary\n\n### Problem\nx y z\n", [closing, confirm]),
    ("Closing Summary below a marker", "<!-- idd:closing-summary -->\n## Closing Summary\n\n### Problem\nx y z\n", [closing]),
    ("Closing Summary (retroactive)", "## Closing Summary (retroactive — auto-closed via pr-body)\n\nx y z\n", [closing]),
    ("a drifted closing summary", "# closing\u3000summary_v2\n\nx y z\n", [lambda b: closing_audit(b) == "casing"]),
    ("the follow-up ledger", LEDGER, [ledger]),
    ("a ledger from before the marker", "### Follow-up Findings Filed\n\n- Filed: #91\n", [legacy_ledger]),
    ("Decision", "## 🎯 Decision\n\n> **Original** (2026-12-01):\n> 「x」\n", [decision]),
    ("Decision below an HTML comment", "<!-- note --> \n## Decision\n\n> **Original**: x\n", [decision]),
    ("Meeting Plan", "## Meeting Plan: Issue #7\n\n### Phase C\n- [ ] x\n", [meeting, first_line_is("## Meeting Plan")]),
    ("Strategy (meeting deliberation)", "### Strategy (meeting deliberation)\n\n- x\n", [meeting, first_line_is("### Strategy")]),
    ("Spec tasks", "## Spec tasks (change idd-7-x)\n\n1. x\n", [first_line_is("## Spec tasks (change idd-7-x)")]),
    ("the dashboard", "<!-- idd:dashboard -->\n## 📊 For Reviewer / Collaborator\n\n**現在**：x\n", [first_line_is("<!-- idd:dashboard -->")]),
    ("a comment with a marker and a heading of its own", "<!-- idd:comment type=decision -->\n## 決定（2026-12-19）\n\nx\n", [first_line_is("<!-- idd:comment type=decision -->")]),
]
for name, body, readers in CASES:
    out = noted(body)
    for i, reader in enumerate(readers):
        label = getattr(reader, "__name__", "reader").replace("<lambda>", "reader")
        check(f"{name}: {label} {i} finds the comment as posted", reader(body), body)
        check(f"{name}: and with a prepended note", reader(out), out)
        check(f"{name}: and with a second one", reader(noted(out)), noted(out))
    check(f"{name}: the note is there once", out.count(NOTE) == 1, out)
    # nothing of the comment is lost: the same non-blank lines in the same order, around the note and its marker
    kept = [l for l in out.split("\n") if l.strip() and l != NOTE and not l.startswith("<!-- idd:edit")]
    check(f"{name}: every line of the comment is kept, in order", kept == [l for l in body.split("\n") if l.strip()], out)

# ── where it goes ──
check("the note stands below the marker and the heading", noted(CASES[0][1]).startswith(
    "<!-- idd:comment type=implementation-complete -->\n## Implementation Complete\n\n" + NOTE + "\n\n**Spec**:"), noted(CASES[0][1]))
check("no --- below a heading: --correct --section of that heading still reaches the whole section",
      "\n---\n" not in noted(DIAG), noted(DIAG))
newest = noted(noted(DIAG, "first"), "second")
check("the newest note is the upper one", newest.index("second") < newest.index("first"), newest)
two = noted(DIAG, "first line\n**Spec**: change other\n\n## Not a heading")
check("every line of a longer reason is quoted, so none reads as a line of the comment",
      "\n> **Spec**: change other\n>\n> ## Not a heading\n" in two, two)
crlf = noted("## Diagnosis\r\n\r\n### Residue\r\n- x\r\n")
check("a comment with CRLF keeps its first line", crlf.startswith("## Diagnosis\r\n") and residue(crlf), crlf)

# Other comments: the note stays on top, as it was. The list of openings is closed.
for name, body in [
    ("plain text", "stale analysis\n"),
    ("a heading that is not in the list", "## Analysis\n\nx\n"),
    ("a word that only contains a listed one", "## Misdiagnosis of the bug\n\nx\n"),
    ("a listed heading further down", "Some text.\n\n## Diagnosis\n\nx\n"),
    ("a listed heading inside a quotation", "> ## Diagnosis\n>\n> x\n\ny\n"),
    ("a marker that is not in the list", "<!-- other:thing -->\ntext\n"),
    ("a marker left open", "<!-- idd:comment type=note\n-->\ntext\n"),
]:
    out = noted(body)
    check(f"{name}: the note goes on top, with its separator", out.startswith(NOTE + "\n\n---\n\n" + body.rstrip("\n")), out)

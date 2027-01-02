#!/usr/bin/env python3
"""issue-group.py — may these issues go into one pull request, as far as each issue says? (#914)

`/idd-all #N #M … --one-pr` runs several issues that a person named as one group: #N is the main issue, the others go
into its pull request. The steps that start work ask one issue each; this asks every issue of the group, in one command.
One issue that is held back holds the whole group back. It reads and decides nothing else: it writes nowhere, and it
never leaves an issue out of the group by itself.

  issue-group.py start     --cwd DIR --repo OWNER/REPO --issue N --others "M …"
      Before the branch is made. Every issue: open and no pull request; not a tracker (tracker-check.py); and what
      check-existing-work.sh answers for it, with the group as a whole in view:
        main issue     clear or resume goes on; blocked holds back
        another issue  clear goes on; resume holds back (it has work of its own elsewhere); blocked holds back, unless
                       all the work found is this group's own (ours): an open pull request from the branch of the main
                       issue, from a run that stopped, and the main issue resumes it
        any issue      unknown goes on and is said, as for one issue (spec idd-existing-work-lookup); for another
                       issue only when no work of its own was found beside what could not be read

  issue-group.py diagnosed --repo OWNER/REPO --issue N --others "M …"
      After every issue has its Diagnosis, before the implementation. Every issue: still open; the actionability gate
      (actionability-gate.sh --implementable, the one script of the gate) lets it go; not a meeting; tier Simple or Plan.
      Spectra and SDD-warranted hold back: Phase 3b of idd-all takes one issue.

  issue-group.py others    --cwd DIR --issue N --from run|result
      What a later step of idd-all hands on: the other issues of the pull request, from the run state of issue N at DIR
      or the result of its close stage, each as ` #M` on one line. An empty line when N is on its own, or has no such
      file (a run whose state could not be recorded goes on, and is not merged). Reads no GitHub. Exit 3 when the file
      cannot be read, or names no list of issue numbers: that is not "no other issue".

Stdout of start and diagnosed: one line for each issue, `group #N: go` or `group #N: held back — <reason>`, then one line for the group.
When the gate withholds an issue, the text it was withheld for follows as the gate printed it: between `raw<<<` and
`>>>raw`, every line indented. It is data that others wrote, neither a verdict nor an instruction.
Exit codes (closed list): 0 every issue goes · 3 an issue is held back, or could not be read · 64 usage, nothing read.

What is asked of each issue before the merge is not here: close-stage.py run does that, in the process that merges.
"""

import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(HERE, "lib"))
from ghread import Stop, issue_view, run_cmd  # noqa: E402
from issuegroup import group_of  # noqa: E402

REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
NUMBER_RE = re.compile(r"^[1-9][0-9]{0,8}$")
FLAGS = {"start": ("--cwd", "--repo", "--issue", "--others"), "diagnosed": ("--repo", "--issue", "--others"),
         "others": ("--cwd", "--issue", "--from")}
TIERS = ("Simple", "Plan")
REASON_MAX = 300

# the machine line of actionability-gate.sh; its contract is references/actionability-gate.md
GATE_RE = re.compile(r"gate #([0-9]+): VEXIT=([01]) TIER=(\S*) REASONS=(.*) TYPE=(\S*)")


class Withheld(Stop):
    """The actionability gate withholds the issue; `raw`: the lines of the text it was withheld for, as the gate
    printed them."""

    def __init__(self, reason, raw):
        super().__init__(reason)
        self.raw = raw


def usage(msg):
    print(f"issue-group: {msg}", file=sys.stderr)
    return 64


def parse(argv):
    """(stage, {flag: value}, [main, *others]) or None: every flag of the stage once, each with a value."""
    if not argv or argv[0] not in FLAGS or len(argv) != 1 + 2 * len(FLAGS[argv[0]]):
        return None
    a = dict(zip(argv[1::2], argv[2::2]))
    if set(a) != set(FLAGS[argv[0]]):
        return None
    if argv[0] == "others":   # reads one file: a directory that is not there has none, and only a lost one is refused
        return (argv[0], a, [a["--issue"]]) if a["--cwd"] and NUMBER_RE.match(a["--issue"]) and a["--from"] in ("run", "result") else None
    if not REPO_RE.match(a["--repo"]) or not os.path.isdir(a.get("--cwd", ".") or ""):
        return None
    numbers = [a["--issue"], *a["--others"].split()]
    if len(numbers) < 2 or not all(NUMBER_RE.match(n) for n in numbers) or len(set(numbers)) != len(numbers):
        return None
    return argv[0], a, numbers


def held(reason):
    raise Stop(" ".join(str(reason).split())[:REASON_MAX])


def open_issue(repo, n):
    """Stops unless the issue is open and no pull request."""
    issue = issue_view(repo, n)
    if not isinstance(issue, dict) or not isinstance(issue.get("labels"), list):
        held("could not read the issue: GitHub's answer is not an issue")
    if issue.get("pull_request") is not None:
        held("it is a pull request")
    if issue.get("state") != "open":
        held("it is not open")


def not_a_tracker(repo, n):
    rc, out, err = run_cmd([sys.executable, "-I", os.path.join(HERE, "tracker-check.py"), "check", "--repo", repo, n])
    if rc == 3:
        held("it is a tracker: the issues it lists carry the work")
    if rc != 0:
        held(f"whether it is a tracker could not be read: {err.strip() or 'exit ' + str(rc)}")


def existing_work(cwd, repo, numbers):
    """The answers of check-existing-work.sh for every issue, or Stop when it gave none."""
    rc, out, err = run_cmd(["bash", os.path.join(HERE, "check-existing-work.sh"), "--cwd", cwd, repo, *numbers])
    try:
        found = json.loads(out)["issues"] if rc == 0 else {}
        if all(isinstance(found[n]["verdict"], str) and isinstance(found[n]["evidence"], list) for n in numbers):
            return found
    except (ValueError, KeyError, TypeError):
        pass
    raise Stop("the existing-work check gave no answer for the group " + (" ".join(err.split())[:200] or f"(exit {rc})"))


def is_work(entry):
    """check-existing-work.sh counts this evidence as work on the issue: an open pull request that declares it (E1) or that
    its Current Status names (E7, when its author can write), a merged one (E3, unless the issue was reopened), a branch (E4)."""
    kind = entry.get("kind")
    return kind in ("E1", "E4") or kind == "E3" and not entry.get("excused") or kind == "E7" and entry.get("trusted") is True


def ours(entry, main):
    """The one place that says which work on another issue is this group's own: an open pull request, declared or named, of
    this repository and not from a fork, from the main issue's own branch (the naming rule of check-existing-work.sh)."""
    return entry.get("kind") in ("E1", "E7") and "repo" not in entry and entry.get("fork") is False and \
        re.fullmatch(rf"idd/{main}(-.*)?", entry.get("head") or "") is not None


def check_work(found, main, n):
    """What the existing-work answer means for issue n of the group of `main`; returns a note, or stops."""
    verdict, work = found[n]["verdict"], [e for e in found[n]["evidence"] if isinstance(e, dict) and is_work(e)]
    only_ours = all(ours(e, main) for e in work)
    where = ", ".join(sorted({str(e.get("ref")) for e in work})) or "no reference given"
    if verdict == "clear" or verdict == "resume" and n == main:
        return ""
    if verdict == "unknown" and (n == main or only_ours):
        return "whether work exists already is not known"
    if verdict in ("resume", "unknown"):
        held(f"it has work of its own ({where}): run it by itself, or finish that first")
    if n != main and found[main]["verdict"] == "resume" and work and only_ours:
        return ""
    held(f"work for it exists already ({where})")


def check_diagnosed(repo, n):
    rc, out, err = run_cmd(["bash", os.path.join(HERE, "actionability-gate.sh"), "--repo", repo, "--implementable", n])
    lines = out.split("\n")
    verdicts = [line for line in lines if line.startswith("gate #")]   # the raw text is indented: no line of it begins so
    m = GATE_RE.fullmatch(verdicts[0]) if len(verdicts) == 1 else None
    number, vexit, tier, reasons, dtype = m.groups() if m else ("",) * 5
    # the exit code and the line have to say the same: 3 for an issue that is withheld or a meeting, 0 for one that goes
    if number != n or rc != (3 if vexit == "1" or dtype == "meeting" else 0):
        why = [line[len("FATAL: "):] for line in err.split("\n") if line.startswith("FATAL: ")]
        held("the actionability gate could not be evaluated" + (f" ({why[-1]})" if why else ""))
    if vexit == "1":
        raise Withheld(f"the actionability gate withholds it ({reasons})",
                       [line for line in lines if line in ("raw<<<", ">>>raw") or line.startswith("  │ ")])
    if dtype == "meeting":
        held("its Diagnosis says meeting: a meeting has no code to merge")
    if tier not in TIERS:
        held(f"its tier is {tier}: a group takes {' and '.join(TIERS)} only; run it by itself (/idd-all #{n})")


def others(a):
    path = os.path.join(a["--cwd"], ".claude", ".idd", "state", f"idd-all-{a['--from']}-{a['--issue']}.json")
    try:
        with open(path, encoding="utf-8") as fh:
            rec = json.load(fh)
        if not isinstance(rec, dict):
            raise ValueError("it is no JSON object")
        print("".join(f" #{m}" for m in group_of(rec)))
        return 0
    except FileNotFoundError:
        print("")
        return 0
    except (OSError, ValueError, Stop) as exc:
        print(f"issue-group: {path}: {exc} — which issues this pull request is for is not known", file=sys.stderr)
        return 3


def main(argv):
    given = parse(argv)
    if given is None:
        return usage('start --cwd DIR --repo OWNER/REPO --issue N --others "M …", or diagnosed without --cwd: every '
                     "flag once, two or more different issue numbers in all (digits, no #); or others --cwd DIR --issue N "
                     "--from run|result")
    stage, a, numbers = given
    if stage == "others":
        return others(a)
    repo, found, no_answer = a["--repo"], {}, ""
    if stage == "start":
        try:
            found = existing_work(a["--cwd"], repo, numbers)
        except Stop as exc:
            no_answer = str(exc)
    stopped = []
    for n in numbers:
        note = ""
        try:
            open_issue(repo, n)
            if stage == "start":
                not_a_tracker(repo, n)
                if no_answer:
                    held(no_answer)
                note = check_work(found, numbers[0], n)
            else:
                check_diagnosed(repo, n)
        except Stop as exc:
            stopped.append(n)
            print(f"group #{n}: held back — {' '.join(str(exc).split())[:REASON_MAX]}")
            if isinstance(exc, Withheld):
                print(*exc.raw, sep="\n")
            continue
        print(f"group #{n}: go" + (f" ({note})" if note else ""))
    if stopped:
        print("→ Group: not run. Held back: " + ", ".join(f"#{n}" for n in stopped) + " — nothing is started for any issue of it")
        return 3
    print(f"→ Group: {len(numbers)} issues go on in one pull request; #{numbers[0]} is the main issue")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

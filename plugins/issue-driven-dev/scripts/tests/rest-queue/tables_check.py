#!/usr/bin/env python3
"""Exhaustive checks of the two tables in rest-queue.py (#478): argument forms and issue classes.

Each table is stated a second time here, independently, and compared with the helper over every
combination of a small world. Prints one line per failure; exit 0 only when there is none.
"""
import importlib.util
import itertools
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPEC = importlib.util.spec_from_file_location("rest_queue", os.path.join(HERE, "..", "..", "rest-queue.py"))
rq = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(rq)

failures, checks = [], 0


def check(name, expected, actual):
    global checks
    checks += 1
    if expected != actual:
        failures.append(f"{name}: expected {expected!r}, got {actual!r}")


# spec-example: idd-all-rest / argument forms
ARG_ROWS = [
    ([], "rest"),
    (["rest"], "rest"),
    (["--pr"], "rest"),
    (["--review", "--cwd", "/tmp/x"], "rest"),
    (["rest", "--no-pr"], "rest"),
    (["rest", "#12"], "refuse"),
    (["#12", "rest"], "refuse"),
    (["--in-chain"], "refuse"),
    (["rest", "--in-chain"], "refuse"),
    (["--reveiw"], "refuse"),
    (["--cwd"], "refuse"),
    ([""], "refuse"),
    (["  "], "refuse"),
    (["last"], "refuse"),
    (["last", "--pr"], "refuse"),
    (["#12"], "other"),
    (["#12", "#13"], "other"),
    (["Rest"], "other"),
    (["rest in peace"], "other"),
    (["last call for papers"], "other"),
    (["#12", "--in-chain"], "other"),
    (["#12", "--keep-branch"], "other"),
    (["--accept-no-cross-model"], "rest"),
    (["#12", "--stop", "early"], "other"),
    (["--stop", "exhaustive-all"], "rest"),
    (["--stop=early", "rest"], "rest"),
    (["--stop", "rest"], "rest"),
    (["--stop"], "refuse"),
    (["#12", "--stop", "--review"], "refuse"),
]
for argv, mode in ARG_ROWS:
    got, reason = rq.classify_args(argv)
    check(f"args {argv}", mode, got)
    check(f"args {argv} has a reason only when refused", mode == "refuse", bool(reason))

# The value of --cwd and of --stop is never a positional argument, whatever it looks like.
for argv, mode in [(["--cwd", "rest"], "rest"), (["--cwd=rest"], "rest"), (["--cwd", "--pr"], "refuse"),
                   (["--cwd="], "refuse"), (["--cwd", "x", "#12"], "other"),
                   (["--stop", "last"], "rest"), (["--stop=#12"], "rest"), (["--stop="], "refuse"), (["--stop", "x", "#12"], "other")]:
    check(f"args {argv}", mode, rq.classify_args(argv)[0])


def args_oracle(positionals, flags, unknown):
    if unknown or any(not p.strip() for p in positionals):
        return "refuse"
    if len(positionals) >= 2 and "rest" in positionals:
        return "refuse"
    if not positionals or positionals == ["rest"]:
        return "refuse" if "--in-chain" in flags else "rest"
    if positionals == ["last"]:
        return "refuse"
    return "other"


check("args: the reason for last names rest", True, "rest" in rq.classify_args(["last"])[1])
WORDS = ["rest", "#12", "some text", "last", ""]
FLAGS = ["--pr", "--no-pr", "--review", "--in-chain", "--keep-branch", "--cwd", "--stop"]
for k in range(3):
    for positionals in itertools.product(WORDS, repeat=k):
        for r in range(len(FLAGS) + 1):
            for flags in itertools.combinations(FLAGS, r):
                for unknown in (False, True):
                    tokens = []
                    for f in flags:
                        tokens += [f, "/tmp/x"] if f == "--cwd" else [f, "rest"] if f == "--stop" else [f]
                    if unknown:
                        tokens.append("--bogus")
                    expected = args_oracle(list(positionals), flags, unknown)
                    for argv in (list(positionals) + tokens, tokens + list(positionals)):
                        got = rq.classify_args(argv)[0]
                        check(f"args small world {argv}", expected, got)
                        if got == "rest":   # the property the mode exists for
                            check(f"rest implies no other positional {argv}", True, set(positionals) <= {"rest"})

# spec-example: idd-all-rest / class precedence
YES, NO = True, False
CLASS_ROWS = [
    # author writes, editor writes, commenters write, releasers write, tracker, readable, open clarity, gate group, meeting, verified → class
    (NO, YES, YES, YES, NO, YES, NO, "actionable", NO, NO, "outsider"),
    (YES, NO, YES, YES, NO, YES, NO, "actionable", NO, NO, "outsider"),
    (YES, YES, NO, YES, NO, YES, NO, "actionable", NO, NO, "outsider"),
    (YES, YES, YES, NO, NO, YES, NO, "actionable", NO, NO, "outsider"),
    (YES, YES, YES, NO, NO, YES, NO, "undiagnosed", NO, NO, "outsider"),
    (YES, YES, YES, NO, YES, YES, YES, "parked", NO, YES, "outsider"),
    (NO, YES, YES, YES, YES, YES, YES, "parked", NO, YES, "outsider"),
    (NO, YES, YES, YES, NO, NO, NO, "actionable", NO, NO, "outsider"),
    (YES, YES, YES, YES, YES, YES, YES, "blocked", NO, NO, "tracker"),
    (YES, YES, YES, YES, YES, NO, NO, "actionable", NO, NO, "tracker"),
    (YES, YES, YES, YES, NO, NO, NO, "actionable", NO, NO, "unreadable"),
    (YES, YES, YES, YES, NO, NO, NO, "blocked", YES, NO, "unreadable"),
    (YES, YES, YES, YES, NO, YES, YES, "blocked", NO, YES, "needs-person"),
    (YES, YES, YES, YES, NO, YES, NO, "parked", YES, YES, "parked"),
    (YES, YES, YES, YES, NO, YES, NO, "blocked", NO, YES, "blocked"),
    (YES, YES, YES, YES, NO, YES, NO, "actionable", YES, YES, "meeting"),
    (YES, YES, YES, YES, NO, YES, NO, "actionable", NO, YES, "verified"),
    (YES, YES, YES, YES, NO, YES, NO, "actionable", NO, NO, "candidate"),
    (YES, YES, YES, YES, NO, YES, NO, "undiagnosed", NO, NO, "candidate"),
]
KEYS = ("author_writes", "editor_writes", "commenters_write", "releasers_write", "tracker", "readable", "open_clarity", "group", "meeting",
        "verified")
# spec-example: idd-all-rest / where a dependency decides (#1000)
# tracker, open clarity, gate group, waits for an open issue, meeting, verified, dependencies unread, editor not known → class
DEPENDENCY_ROWS = [
    (NO, NO, "actionable", YES, NO, NO, NO, NO, "blocked"),
    (NO, NO, "undiagnosed", YES, NO, YES, YES, NO, "blocked"),
    (NO, NO, "actionable", NO, NO, NO, YES, NO, "dependencies-unread"),
    (NO, NO, "actionable", NO, NO, YES, YES, NO, "verified"),
    (NO, YES, "actionable", YES, NO, NO, YES, NO, "needs-person"),
    (YES, NO, "actionable", YES, NO, NO, YES, NO, "tracker"),
    (NO, NO, "actionable", NO, NO, NO, NO, YES, "editor-unknown"),
    (NO, NO, "actionable", NO, NO, NO, YES, YES, "editor-unknown"),
    (NO, NO, "actionable", YES, NO, NO, NO, YES, "blocked"),
    (NO, NO, "actionable", NO, NO, YES, NO, YES, "verified"),
]
OTHERS = dict.fromkeys(("author_writes", "editor_writes", "commenters_write", "releasers_write", "readable"), YES)


def classify(facts):
    """rq.classify, or the name of the exception: a table that does not know an input fails the check, not the run."""
    try:
        return rq.classify(facts)
    except Exception as exc:
        return f"<{type(exc).__name__}>"


for row in CLASS_ROWS:
    check(f"class {row[:-1]}", row[-1], classify(dict(zip(KEYS, row[:-1]), waits=NO, deps_unread=NO, edit_doubt=NO)))
for row in DEPENDENCY_ROWS:
    check(f"class with a dependency {row[:-1]}", row[-1], classify(dict(zip(
        ("tracker", "open_clarity", "group", "waits", "meeting", "verified", "deps_unread", "edit_doubt"), row[:-1]), **OTHERS)))


def class_oracle(f):
    if not f["author_writes"] or not f["editor_writes"] or not f["commenters_write"] or not f["releasers_write"]:
        return "outsider"
    if f["tracker"]:
        return "tracker"
    if not f["readable"]:
        return "unreadable"
    if f["open_clarity"]:
        return "needs-person"
    if f["group"] == "parked":
        return "parked"
    if f["group"] == "blocked" or f["waits"]:
        return "blocked"
    if f["meeting"]:
        return "meeting"
    if f["verified"]:
        return "verified"
    if f["edit_doubt"]:
        return "editor-unknown"
    if f["deps_unread"]:
        return "dependencies-unread"
    return "candidate"


EXPECTED_CLASSES = ("outsider", "tracker", "unreadable", "needs-person", "parked", "blocked", "meeting", "verified",
                    "editor-unknown", "dependencies-unread", "candidate")
check("the table lists the eleven classes in order", EXPECTED_CLASSES, tuple(name for name, _ in rq.TABLE))
check("CLASSES matches the table", EXPECTED_CLASSES, tuple(rq.CLASSES))
check("every class has a label", set(EXPECTED_CLASSES), set(rq.LABELS))
combos = 0
for values in itertools.product((YES, NO), (YES, NO), (YES, NO), (YES, NO), (YES, NO), (YES, NO), (YES, NO),
                                ("actionable", "parked", "blocked", "undiagnosed"), (YES, NO), (YES, NO), (YES, NO), (YES, NO), (YES, NO)):
    facts = dict(zip(KEYS + ("waits", "deps_unread", "edit_doubt"), values))
    combos += 1
    got = classify(facts)
    check(f"class of {values}", class_oracle(facts), got)
    check(f"exactly one rule decides {values}", True, got in EXPECTED_CLASSES)
    # only a candidate is run, and a candidate has none of the reasons to hold it back
    if got == "candidate":
        check(f"candidate has no hold-back {values}", True,
              facts["author_writes"] and facts["editor_writes"] and facts["commenters_write"] and facts["releasers_write"]
              and not facts["tracker"] and facts["readable"] and not facts["open_clarity"]
              and facts["group"] in ("actionable", "undiagnosed") and not facts["meeting"] and not facts["verified"]
              and not facts["waits"] and not facts["deps_unread"] and not facts["edit_doubt"])
check("16384 combinations were checked", 16384, combos)

for line in failures:
    print("FAIL " + line)
print(f"tables_check: {checks} checks, {len(failures)} failed")
sys.exit(1 if failures else 0)

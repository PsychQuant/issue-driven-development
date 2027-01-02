#!/usr/bin/env python3
"""walk.py — what lib/workflows.py says about a workflow and the files it leads to (#983), for test.sh.

Usage: walk.py <lib-dir>
A repository is a dictionary here, {path: text, or the names in a folder}: no git and no GitHub. Prints one line per check:
ok|bad<TAB>description<TAB>detail.
"""
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import workflows  # noqa: E402

W = ".github/workflows/test.yml"
RUN = "on:\n  push:\n    branches: [main]\njobs:\n  t:\n    steps:\n      - run: %s\n"
UP = "on: push\njobs:\n  t:\n    steps:\n      - uses: ./up\n"
A, B, C = "scripts/tests/a-test.sh", "scripts/build.sh", "scripts/ci"
COMMENT = "# Written next to the binary so `gh release create` can upload both as assets;\n"
# the workflow runs a test, which only searches the build script
GREPS = {W: RUN % f"bash {A}", A: f"#!/bin/bash\ngrep -q x {B}\n", B: "set -e\ngh release create v1\n"}
PLACE = f"{B}:2: gh release, reached through {A}"


def tree(files):
    return [(p, t) for p, t in files.items() if p.startswith(".github/workflows/")], files.get


def asked(after, before=None, named=(), since=None):
    """(what counts, what not_publishing took off), one text per workflow without its path, and whether naming W would help.
    The change is what differs between `since`, by default `before`, and `after`; its added lines are those that `since` has
    not (close-stage/scenarios.sh has how they are read from git)."""
    before = after if before is None else before
    since = before if since is None else since
    changed = {p for p in {**since, **after} if since.get(p) != after.get(p)}
    lines = lambda files, p: files[p].split("\n") if isinstance(files.get(p), str) else []
    added = lambda: next((f"{m.group(0)} to {p}" for p in sorted(changed) if not p.endswith(".md") for line in lines(after, p)
                          if line not in lines(since, p) and (m := workflows.RELEASE_RE.search(line))), "")
    counted, excused, helps = workflows.publishes([tree(before), tree(after)], "main", named, changed, added)
    return [dict(x).get(W, "-") if set(x) <= {W} else str(x) for x in (counted, excused)] + [helps]


def say(what, got, want):
    print("ok" if got == want else "bad", what, "" if got == want else f"got {got!r}, not {want!r}", sep="\t")


def counts(what, files, want):
    say(what, asked(files)[0], want)


# spectra-scenario: idd-pr-hitl-modes / CI runs a script that names another one / which text counts as publishing
counts("a command of a script that a test only searches", GREPS, PLACE)
counts("a comment of that script", {**GREPS, B: f"#!/bin/bash\n{COMMENT}swift build\n"}, PLACE)
counts("an echo that prints the command", {**GREPS, B: 'swift build\necho "Now run: gh release create v1"\n'}, PLACE)
counts("a script that only a comment names", {**GREPS, A: f"# see {B}\ntrue\n"}, PLACE)
counts("a comment of the workflow", {W: "on: push\n# does not publish\njobs: {}\n"}, "line 2: publish")
counts("a script without such a text", {**GREPS, B: "swift build\n"}, "-")
counts("a script that begins like the listing of a folder", {W: RUN % "bash scripts/ci.sh", "scripts/ci.sh": "tree x:scripts/ci.sh\n\nbash scripts/s2.sh\n", "scripts/s2.sh": "npm publish\n"},
       "scripts/s2.sh:1: npm publish, reached through scripts/ci.sh")
counts("a comment between two lines that would make a command", {W: RUN % "make" + "  # package it\n  release:\n    steps: []\n"}, "-")

# spectra-scenario: idd-pr-hitl-modes / the reason says where the text is / what the reason names
deep = {W: RUN % "bash scripts/s0.sh", **{f"scripts/s{i}.sh": f"bash scripts/s{i + 1}.sh\n" for i in range(4)}}
folder = {W: RUN % f"shellcheck {C}/*.sh", C: ["lint.sh", "release.sh"], f"{C}/lint.sh": "true\n", f"{C}/release.sh": "true\n"}
IN_FOLDER = f"{C}/release.sh: its name, reached through {C}"
moved = {**GREPS, B: "set -e\n\n\ngh release create v1\n"}
counts("the workflow itself", {W: RUN % "npm publish"}, "line 7: npm publish")
counts("the files that lead there", {**deep, "scripts/s2.sh": "npm publish\n"}, "scripts/s2.sh:1: npm publish, reached through scripts/s0.sh, scripts/s1.sh")
counts("the same text twice in a file", {**GREPS, B: "set -e\ngh release download v0\n\ngh release create v1\n"}, f"{B}:2, 4: gh release, reached through {A}")
counts("five places", {W: RUN % "|\n          npm publish\n          vercel\n          netlify\n          wrangler\n          gh release"},
       "line 8: npm publish; line 9: vercel; line 10: netlify; line 11: wrangler; line 12: gh release")
counts("a file in a folder that is named", folder, IN_FOLDER)
counts("a workflow in another repository", {W: "on: push\njobs:\n  r:\n    uses: org/x/.github/workflows/release.yml@v1\n"},
       "line 4: calls org/x/.github/workflows/release.yml, a workflow in another repository")
counts("an action that is not there", {W: UP}, "line 5: uses ./up, which cannot be read")
counts("calls nested too deep", {**deep, "scripts/s4.sh": "bash scripts/s5.sh\n", "scripts/s5.sh": "true\n"},
       "scripts/s4.sh:1: calls nested too deep to read, reached through scripts/s0.sh, scripts/s1.sh, scripts/s2.sh, scripts/s3.sh")
counts("files that name each other, and the workflow", {W: GREPS[W], A: f"bash {B} {W}\n", B: f"bash {A}\nnpm publish\n"},
       f"{B}:2: npm publish, reached through {A}")
began = time.process_time()
counts("a text on each of 30,000 lines", {**GREPS, B: "vercel\n" * 30000}, f"{B}:{', '.join(map(str, range(1, 30001)))}: vercel, reached through {A}")
say("they are found in seconds, not in minutes", time.process_time() - began < 5, True)
say("a text that the change moves", asked(moved, GREPS)[0], f"{B}:4: gh release, reached through {A}")
say("a text that the change takes away", asked({**GREPS, B: "true\n"}, GREPS)[0], f"{PLACE}, only on main")
second = {**GREPS, W: RUN % f"bash {A}; bash scripts/second.sh", "scripts/second.sh": f"grep -q y {B}\n"}
say("a text that stays, and the change takes away one of two ways there", asked({**second, "scripts/second.sh": "true\n"}, second)[0], PLACE)

# spectra-scenario: idd-pr-hitl-modes / the user says that a workflow does not publish / when not_publishing lets the merge go on
LOOP = {**GREPS, W: RUN % f"bash {A}; for t in scripts/tests/*.sh; do bash $t; done", "scripts/tests/b-test.sh": "true\n", "ci/skip.txt": "old.sh\nbuild.sh\n"}
action = {W: UP, "up/action.yml": "runs: {main: run.js}\n", "up/action.yaml": "runs: npm publish\n"}


def named(what, after, before, file="", place=PLACE, adds="", **more):
    """A named workflow: it stops and names `file`, or the merge goes on and the result names the place."""
    stop = f"{place} (named in not_publishing, but the change {f'adds {adds} to' if adds else 'touches'} {file})"
    say(what, asked(after, before, [W], **more)[:2], [stop, "-"] if file else ["-", place])


named("the change touches another file", {**GREPS, "scripts/other.sh": "true\n"}, GREPS)
# what the search opened: the line with `gh release` is the same before and after, only the line that leads to it is not
named("the change runs what a test only searched", {**GREPS, A: f"bash {B}\n"}, GREPS, A)
named("the change edits the script", GREPS, {**GREPS, B: "set +e\ngh release create v1\n"}, B)
named("the change edits the workflow", {**GREPS, W: GREPS[W] + "# x\n"}, GREPS, W)
named("the change makes a second script lead there", {**second, "scripts/second.sh": f"bash {B}\n"}, {**second, "scripts/second.sh": "true\n"}, "scripts/second.sh")
named("the change makes a second script lead there no longer", {**second, "scripts/second.sh": "true\n"}, second, "scripts/second.sh")
named("the change edits a script that does not lead there", {**second, "scripts/second.sh": "true\n"}, {**second, "scripts/second.sh": "false\n"}, "scripts/second.sh")
named("the change brings a script that the workflow names", {**second, "scripts/second.sh": "true\n"}, {k: v for k, v in second.items() if k != "scripts/second.sh"}, "scripts/second.sh")
named("the change takes away the action that was used in place of another one", {k: v for k, v in action.items() if k != "up/action.yml"}, action,
      "up/action.yml", "up/action.yaml:1: npm publish")
named("the change touches nothing of it, and the default branch went on", GREPS, {**GREPS, A: f"grep -qx x {B}\n"}, since=GREPS)
# a line that the change adds, where the search opened nothing: each step that the verify reports of #983 named
SCRIPT, NPM, MAKE = "%s\n", '{"scripts": {\n"x": "%s"}}\n', "x:\n\t%s\n"
for step, place, file, holds in (("./release.sh --check", "release.sh", "release.sh", SCRIPT), ("bash ci/release.sh --check", "release.sh", "ci/release.sh", SCRIPT),
                                 ("bash './scripts/release.sh' --check", "release.sh", "scripts/release.sh", SCRIPT), ("python3 release.py", "release.py", "release.py", SCRIPT),
                                 ("npm run release:check", "npm run release", "package.json", NPM), ("npm run-script deploy", "deploy", "package.json", NPM),
                                 ("yarn run deploy --dry-run", "deploy", "package.json", NPM), ("yarn workspace web deploy", "deploy", "web/package.json", NPM),
                                 ("make release-check", "make release", "Makefile", MAKE), ("make build deploy", "deploy", "GNUmakefile", MAKE),
                                 ("make -C web publish", "publish", "web/Makefile", MAKE), ("just release", "just release", "justfile", MAKE)):
    was = {W: RUN % step, file: holds % "true"}
    named(f"`{step}`, and the change adds a command to {file}", {**was, file: holds % "npm publish"}, was, file, f"line 7: {place}", "npm publish")
    named(f"`{step}`, and the change touches another file", {**was, "x.sh": "true\n"}, was, place=f"line 7: {place}")
named("the change adds a command to a test that a loop runs", {**LOOP, "scripts/tests/b-test.sh": "npm publish\n"}, LOOP, "scripts/tests/b-test.sh", adds="npm publish")
named("the change adds a command to another script of a folder whose scripts run", {**folder, f"{C}/lint.sh": "npm publish\n"}, folder, f"{C}/lint.sh", IN_FOLDER, "npm publish")
pinned = {**action, "up/action.yml": "runs: {main: run.js} # publish\n", "up/run.js": "1\n"}
named("the change adds a command to a file of an action", {**pinned, "up/run.js": 'run("npm publish")\n'}, pinned, "up/run.js", "up/action.yml:1: publish", "npm publish")
named("the change edits another file of an action", {**pinned, "up/run.js": "2\n"}, pinned, place="up/action.yml:1: publish")
named("the change adds a comment that names a command", {**GREPS, "app.py": "# npm publish is run by hand\n"}, GREPS, "app.py", adds="npm publish")
named("the change adds the text to a changelog", {**GREPS, "CHANGELOG.md": "npm publish runs by hand\n"}, GREPS)
named("the change takes such a line away", {**GREPS, "app.py": "true\n"}, {**GREPS, "app.py": "npm publish\ntrue\n"})
# what is not seen: nothing that the search opened is touched, and no such text is added
named("the change calls the script from a test that a loop runs", {**LOOP, "scripts/tests/b-test.sh": f"bash {B}\n"}, LOOP)
named("the change takes the script off a list of what a loop leaves out", {**LOOP, "ci/skip.txt": "old.sh\n"}, LOOP)
other = {W: "on: push\njobs:\n  r:\n    uses: org/x/.github/workflows/tests.yml@v1\n"}
named("a workflow in another repository", other, other, place="line 4: calls org/x/.github/workflows/tests.yml, a workflow in another repository")
say("an action that is not there, in a named workflow", asked({W: UP}, named=[W])[:2],
    ["line 5: uses ./up, which cannot be read (named in not_publishing, which does not cover what cannot be read)", "-"])
say("another workflow is named", asked(GREPS, named=[".github/workflows/x.yml"]), [PLACE, "-", True])
README = ".github/workflows/README.md"
say("a file that is no workflow is named too", asked({**GREPS, README: "They do not publish.\n"}, named=[W, README])[:2], ["-", str({W: PLACE, README: "line 1: publish"})])

# what the advice in the reason depends on (close-stage/scenarios.sh has the reason itself)
say("naming the workflow would help", asked(GREPS)[2], True)
say("naming it would not help: what is there cannot be read", asked({W: UP})[2], False)
say("naming it would not help: the change touches the script", asked(GREPS, {**GREPS, B: "true\n"})[2], False)
say("naming it would not help: the change adds a command", asked({**GREPS, "app.py": "npm publish\n"}, GREPS)[2], False)
say("naming it would not help: it is named already", asked({**GREPS, A: f"bash {B}\n"}, GREPS, [W])[2], False)

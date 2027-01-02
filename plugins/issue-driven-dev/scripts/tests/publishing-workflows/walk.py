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
    The change is what differs between `since`, by default `before`, and `after`."""
    before = after if before is None else before
    since = before if since is None else since
    changed = {p for p in {**since, **after} if since.get(p) != after.get(p)}
    texts = lambda: {p: [x[p] for x in (since, after) if isinstance(x.get(p), str)] for p in changed}
    counted, excused, helps = workflows.publishes([tree(before), tree(after)], "main", named, changed, texts)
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
LOOP = {**GREPS, W: RUN % f"bash {A}; for t in scripts/tests/*.sh; do bash $t; done", "scripts/tests/b-test.sh": "true\n", "Makefile": "test:\n\ttrue\n"}
action = {W: UP, "up/action.yml": "runs: {}\n", "up/action.yaml": "runs: npm publish\n"}


def named(what, after, before, file="", place=PLACE, **more):
    """A named workflow: it stops and names `file`, or the merge goes on and the result names the place."""
    stop = f"{place} (named in not_publishing, but the change touches {file})"
    say(what, asked(after, before, [W], **more)[:2], [stop, "-"] if file else ["-", place])


named("the change touches another file", {**GREPS, "scripts/other.sh": "true\n"}, GREPS)
named("the change touches a changelog that names the script", {**GREPS, "CHANGELOG.md": f"{B} is new\n"}, GREPS)
# the line with `gh release` is the same before and after: what changed is the line that leads to it
named("the change runs what a test only searched", {**GREPS, A: f"bash {B}\n"}, GREPS, A)
named("the change edits the script", GREPS, {**GREPS, B: "set +e\ngh release create v1\n"}, B)
named("the change edits the workflow", {**GREPS, W: GREPS[W] + "# x\n"}, GREPS, W)
named("the change makes a second script lead there", {**second, "scripts/second.sh": f"bash {B}\n"}, {**second, "scripts/second.sh": "true\n"}, "scripts/second.sh")
named("the change makes a second script lead there no longer", {**second, "scripts/second.sh": "true\n"}, second, "scripts/second.sh")
named("the change runs the script from a test that a loop runs", {**LOOP, "scripts/tests/b-test.sh": 'bash "$(dirname "$0")/../build.sh"\n'}, LOOP, "scripts/tests/b-test.sh")
named("the change runs the script from a Makefile", {**LOOP, "Makefile": "test:\n\tcd scripts && ./build.sh\n"}, LOOP, "Makefile")
SKIP = {**LOOP, W: RUN % f"bash {A}; for s in $(ls scripts | grep -vxFf ci/skip.txt); do bash scripts/$s; done"}
named("the change takes the script off a list of what a loop leaves out", {**SKIP, "ci/skip.txt": "old.sh\n"}, {**SKIP, "ci/skip.txt": "old.sh\nbuild.sh\n"}, "ci/skip.txt")
named("the change takes that list away", SKIP, {**SKIP, "ci/skip.txt": "build.sh\n"}, "ci/skip.txt")
named("the change calls a file on the way from a Makefile", {**LOOP, "Makefile": f"test:\n\tREALLY=1 {A}\n"}, LOOP, "Makefile")
named("the change touches a file that names the workflow", {**GREPS, "run.sh": "gh workflow run test.yml\n"}, GREPS, "run.sh")
named("the change touches names that only hold the name of the script", {**GREPS, "notes.txt": "rebuild.sh my-build.sh build.sh.bak builds.sh\n"}, GREPS)
BIN = {W: RUN % "bin/build --check", "bin/build": "npm publish\n"}
named("the change has the name of a script without a dot as a word", {**BIN, "app.py": "rebuild = build = 1\n"}, BIN, place="bin/build:1: npm publish")
named("the change runs a script without a dot in its name", {**BIN, "app.py": 'run("bin/build")\n'}, BIN, "app.py", "bin/build:1: npm publish")
for step, place, file, does in (("npm run release:check", "npm run release", "package.json", '{"scripts": {"release:check": "%s"}}'),
                                ("yarn deploy --dry-run", "yarn deploy", "web/package.json", '{"scripts": {"deploy": "%s"}}'),
                                ("make release-check", "make release", "Makefile", "release-check:\n\t%s\n"),
                                ("bash scripts/release.sh --check", "release.sh", "scripts/release.sh", "%s\n"),
                                ("bash tools/deploy/run.sh", "deploy", "tools/deploy/run.sh", "%s\n")):
    named(f"the change edits what `{step}` does", {W: RUN % step, file: does % "gh api"}, {W: RUN % step, file: does % "true"}, file, f"line 7: {place}")
    named(f"the change touches another file, and the step is `{step}`", {W: RUN % step, file: does % "true", "x.sh": "true\n"}, {W: RUN % step, file: does % "true"}, place=f"line 7: {place}")
DEPLOY = {W: UP.replace("./up", "./.github/actions/deploy"), ".github/actions/deploy/action.yml": "runs: {main: run.js}\n", ".github/actions/deploy/run.js": "1\n"}
named("the change edits an action whose path has the text", {**DEPLOY, ".github/actions/deploy/run.js": "2\n"}, DEPLOY, ".github/actions/deploy/run.js", "line 5: deploy")
named("the change touches nothing of it, and the default branch went on", GREPS, {**GREPS, A: f"grep -qx x {B}\n"}, since=GREPS)
named("the change edits a file in a folder that is named", {**folder, f"{C}/lint.sh": f"bash {C}/release.sh\n"}, folder, f"{C}/lint.sh", IN_FOLDER)
named("the change takes away the action that was used in place of another one", {k: v for k, v in action.items() if k != "up/action.yml"}, action,
      "up/action.yml", "up/action.yaml:1: npm publish")
other = {W: "on: push\njobs:\n  r:\n    uses: org/x/.github/workflows/tests.yml@v1\n"}
named("a workflow in another repository", other, other, place="line 4: calls org/x/.github/workflows/tests.yml, a workflow in another repository")
say("an action that is not there, in a named workflow", asked({W: UP}, named=[W])[:2],
    ["line 5: uses ./up, which cannot be read (named in not_publishing, which does not cover what cannot be read)", "-"])
say("another workflow is named", asked(GREPS, named=[".github/workflows/x.yml"]), [PLACE, "-", True])

# what the advice in the reason depends on (close-stage/scenarios.sh has the reason itself)
say("naming the workflow would help", asked(GREPS)[2], True)
say("naming it would not help: what is there cannot be read", asked({W: UP})[2], False)
say("naming it would not help: the change touches the script", asked(GREPS, {**GREPS, B: "true\n"})[2], False)
say("naming it would not help: it is named already", asked({**GREPS, A: f"bash {B}\n"}, GREPS, [W])[2], False)

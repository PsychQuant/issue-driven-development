#!/usr/bin/env python3
"""walk.py — what lib/workflows.py says about a workflow and the files it leads to (#983), for test.sh.

Usage: walk.py <lib-dir>
A repository is a dictionary here, {path: text}: no git and no GitHub. Prints one line per check:
ok|bad<TAB>description<TAB>detail.
"""
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import workflows  # noqa: E402

W = ".github/workflows/test.yml"
RUN = "on:\n  push:\n    branches: [main]\njobs:\n  t:\n    steps:\n      - run: %s\n"
A, B, P = "scripts/tests/a-test.sh", "scripts/build.sh", "scripts/p.py"
COMMENT = "# Written next to the binary so `gh release create` can upload both as assets;\n"
CALLS = {W: RUN % f"bash {A}", A: f"#!/bin/bash\nbash {B} --dry-run\n"}       # the workflow runs a test, which runs the build script
GREPS = {**CALLS, A: f"#!/bin/bash\ngrep -q x {B}\n", B: "set -e\ngh release create v1\n"}


def tree(files):
    """As close-stage.py gives it: every line end of a workflow reads as a newline in the list, and read(path) keeps them."""
    return [(p, t.replace("\r\n", "\n").replace("\r", "\n")) for p, t in files.items() if p.startswith(".github/workflows/")], files.get


def asked(after, before=None, named=(), start=None):
    """(what counts, what not_publishing took off), one text per workflow without its path."""
    counted, excused = workflows.publishes([tree(after if before is None else before), tree(after)], "main", named, start and start.get)
    return [dict(x).get(W, "-") if set(x) <= {W} else str(x) for x in (counted, excused)]


def say(what, got, want):
    print("ok" if got == want else "bad", what, "" if got == want else f"got {got!r}, not {want!r}", sep="\t")


def counts(what, files, want):
    say(what, asked(files)[0], want)


def block(lines):
    """A workflow with this script in its run: block."""
    return {W: "on: push\njobs:\n  t:\n    steps:\n      - run: |\n" + "".join(f"          {line}\n" for line in lines)}


# spectra-scenario: idd-pr-hitl-modes / CI runs a script that names another one / which text counts as publishing
counts("a comment in a script two calls deep", {**CALLS, B: f"#!/bin/bash\n{COMMENT}swift build\n"}, "-")
counts("a comment of the workflow", {W: "on: push\n# does not publish\njobs: {}\n"}, "-")
counts("a script that only a comment names", {**CALLS, A: f"# see {B}\ntrue\n", B: "gh release create v1\n"}, "-")
counts("a command two calls deep", {**CALLS, B: "set -e\ngh release create v1\n"}, f"{B}:2: gh release, reached through {A}")
counts("an echo that prints the command", {**CALLS, B: f'#!/bin/bash\n{COMMENT}swift build\necho "Now run: gh release create v1"\n'},
       f"{B}:4: gh release, reached through {A}")
counts("a script that a test only searches", GREPS, f"{B}:2: gh release, reached through {A}")
counts("a comment of a Python script", {W: RUN % f"python3 {P}", P: "# twine upload\nx = 1\n"}, "-")
counts("a string of a Python script", {W: RUN % f"python3 {P}", P: "x = 1\nrun('twine upload dist/*')\n"}, f"{P}:2: twine upload")
counts("a comment of a JavaScript file", {W: RUN % "node scripts/x.js", "scripts/x.js": "// npm publish\n"}, "scripts/x.js:1: npm publish")
counts("a script that cannot be read for sure", {**CALLS, B: "# npm publish\necho 'no end\n"}, f"{B}:1: npm publish, reached through {A}")

# spectra-scenario: idd-pr-hitl-modes / CI runs a script that names another one / lines of a workflow that look like a comment
counts("a comment with an apostrophe", {W: "on: push\n# doesn't publish\njobs: {}\n"}, "line 2: publish")
counts("a here-document with a substitution", block(["cat <<E", "# $(npm publish)", "E"]), "line 7: npm publish")
counts("a here-document that writes a script", block(["cat > r <<E", "#!/usr/bin/env -S npx release-it", "E", "chmod +x r; ./r"]), "line 7: release-it")
counts("the end of a PowerShell comment", block(["<# note", "#> npm publish"]), "line 7: npm publish")
counts("a line for cmd, which knows no comment and runs what stands behind an &", block(["# build & npm publish"]), "line 6: npm publish")
counts("a line that goes on the one before", block(["foo\\", "# ; npm publish"]), "line 7: npm publish")
counts("the same with CR LF at the line ends", {W: block(["foo\\", "# ; npm publish"])[W].replace("\n", "\r\n")}, "line 7: npm publish")
counts("a lone carriage return", block(["# x\rnpm publish"]), "line 6: npm publish")
counts("a comment behind a value", {W: "on: push\njobs: {} # publish\n"}, "line 2: publish")
counts("a remote workflow in a comment", {W: "on: push\njobs:\n  t:\n    # uses: org/x/.github/workflows/release.yml@v1\n    steps: []\n"}, "-")
counts("an action of the repository with a comment", {W: "on: push\njobs:\n  t:\n    steps:\n      - uses: ./.github/actions/up\n",
                                                     ".github/actions/up/action.yml": "runs:\n  # twine upload\n  steps: []\n"}, "-")

# the name and the first line of a file say which language it is; when the two differ, everything counts
counts("no ending, and a first line for bash", {W: RUN % "scripts/tool", "scripts/tool": "#!/usr/bin/env bash\n# npm publish\n"}, "-")
counts("no ending, and a first line for bash with options", {W: RUN % "scripts/tool", "scripts/tool": "#!/bin/bash -euo pipefail\n# npm publish\n"}, "-")
counts("no ending, and a first line for a shell that reads no comments", {W: RUN % "scripts/tool", "scripts/tool": "#!/bin/zsh -i\n# npm publish\n"}, "scripts/tool:2: npm publish")
counts("no ending, and a first line for a shell that was not tried", {W: RUN % "scripts/tool", "scripts/tool": "#!/bin/ksh\n# npm publish\n"}, "scripts/tool:2: npm publish")
counts("no ending, and a first line for Python", {W: RUN % "scripts/tool", "scripts/tool": "#!/usr/bin/python3\n# npm publish\n"}, "-")
counts("no ending and no first line", {W: RUN % "scripts/tool", "scripts/tool": "# npm publish\n"}, "scripts/tool:1: npm publish")
counts("a Python name with a first line for sh", {W: RUN % f"python3 {P}", P: "#!/bin/sh\n# npm publish\n"}, f"{P}:2: npm publish")
counts("a shell name with a first line for another program", {W: RUN % "scripts/x.sh", "scripts/x.sh": "#!/usr/bin/env node\n# npm publish\n"}, "scripts/x.sh:2: npm publish")
counts("another ending with a first line for sh", {W: RUN % "scripts/x.js", "scripts/x.js": "#!/bin/sh\n# npm publish\n"}, "scripts/x.js:2: npm publish")

# spectra-scenario: idd-pr-hitl-modes / the reason says where the text is / what the reason names
deep = {W: RUN % "bash scripts/s0.sh", **{f"scripts/s{i}.sh": f"bash scripts/s{i + 1}.sh\n" for i in range(4)}}
counts("the workflow itself", {W: RUN % "npm publish"}, "line 7: npm publish")
counts("the files that lead there", {**deep, "scripts/s2.sh": "npm publish\n"}, "scripts/s2.sh:1: npm publish, reached through scripts/s0.sh, scripts/s1.sh")
counts("four places", {W: RUN % "|\n          npm publish\n          vercel\n          netlify\n          wrangler"},
       "line 8: npm publish; line 9: vercel; line 10: netlify; and 1 more")
counts("the same text twice in a file", {W: RUN % "|\n          npm publish\n          npm publish"}, "line 8: npm publish")
counts("a workflow in another repository", {W: "on: push\njobs:\n  r:\n    uses: org/x/.github/workflows/release.yml@v1\n"},
       "line 4: calls org/x/.github/workflows/release.yml, a workflow in another repository")
counts("an action that is not there", {W: "on: push\njobs:\n  t:\n    steps:\n      - uses: ./up\n"}, "line 5: uses ./up, which cannot be read")
counts("calls nested too deep", {**deep, "scripts/s4.sh": "bash scripts/s5.sh\n", "scripts/s5.sh": "true\n"},
       "scripts/s4.sh:1: calls nested too deep to read, reached through scripts/s0.sh, scripts/s1.sh, scripts/s2.sh, scripts/s3.sh")
counts("files that name each other, and the workflow", {**CALLS, W: RUN % f"bash {A}", A: f"bash {B} .github/workflows/test.yml\n", B: f"bash {A}\nnpm publish\n"},
       f"{B}:2: npm publish, reached through {A}")
moved = {**CALLS, B: "set -e\n\n\ngh release create v1\n"}
say("a text that the change moves is named once, at its new line", asked(moved, {**CALLS, B: "gh release create v1\n"})[0], f"{B}:4: gh release, reached through {A}")
say("a text that the change takes away", asked({**CALLS, B: "true\n"}, {**CALLS, B: "gh release create v1\n"})[0], f"{B}:1: gh release, reached through {A}, only on main")
say("a text that the change brings", asked({**CALLS, B: "npm publish\n"}, {**CALLS, B: "true\n"})[0], f"{B}:1: npm publish, reached through {A}")

# spectra-scenario: idd-pr-hitl-modes / the user says that a workflow does not publish / when not_publishing lets the merge go on
PLACE = f"{B}:2: gh release, reached through {A}"
say("a named workflow", asked(GREPS, named=[W]), ["-", PLACE])
say("another workflow is named", asked(GREPS, named=[".github/workflows/x.yml"]), [PLACE, "-"])
say("the change touches a file that leads nowhere near", asked({**GREPS, "scripts/other.sh": "true\n"}, GREPS, [W]), ["-", PLACE])


def touched(file):
    return f"{PLACE} (named in not_publishing, but the change touches {file})"


# the line with `gh release` is the same before and after: what changed is the line that leads to it
say("the change runs what a test only searched", asked({**GREPS, A: f"#!/bin/bash\nbash {B}\n"}, GREPS, [W]), [touched(A), "-"])
say("the change touches the file with the text", asked(GREPS, {**GREPS, B: "set +e\ngh release create v1\n"}, [W]), [touched(B), "-"])
second = {**GREPS, W: RUN % f"bash {A}; bash scripts/second.sh", "scripts/second.sh": f"grep -q y {B}\n"}
say("the change touches a second way there", asked({**second, "scripts/second.sh": f"bash {B}\n"}, second, [W]), [touched("scripts/second.sh"), "-"])
say("the change adds a second way there", asked({**second, "scripts/second.sh": f"bash {B}\n"}, {**second, "scripts/second.sh": "true\n"}, [W]),
    [touched("scripts/second.sh"), "-"])
say("the change takes a second way away", asked({**second, "scripts/second.sh": "true\n"}, second, [W]),
    [f"{PLACE}, only on main (named in not_publishing, but the change touches scripts/second.sh)", "-"])
other = {W: "on: push\njobs:\n  t:\n    steps:\n      - uses: ./up\n", "up/action.yaml": "runs: npm publish\n"}
say("the change takes away the action that was used in place of another one", asked(other, {**other, "up/action.yml": "runs: {}\n"}, [W]),
    ["up/action.yaml:1: npm publish (named in not_publishing, but the change touches up/action.yml)", "-"])
say("the default branch went on since the change began", asked(GREPS, {**GREPS, A: f"#!/bin/bash\ngrep -qx x {B}\n"}, [W], GREPS), ["-", PLACE])
say("the change touches the test, and the default branch went on", asked({**GREPS, A: f"#!/bin/bash\nbash {B}\n"}, {}, [W], GREPS), [touched(A), "-"])
say("the change brings a new text into a script of a named workflow", asked({**GREPS, B: "set -e\ngh release create v1\nnpm publish\n"}, GREPS, [W]),
    [f"{touched(B)}; {B}:3: npm publish, reached through {A} (named in not_publishing, but the change touches {B})", "-"])
say("the change touches the workflow", asked({**GREPS, W: GREPS[W] + "# x\n"}, GREPS, [W]), [touched(W), "-"])
say("an action that is not there, in a named workflow", asked({W: "on: push\njobs:\n  t:\n    steps:\n      - uses: ./up\n"}, named=[W]),
    ["line 5: uses ./up, which cannot be read (named in not_publishing, which does not cover what cannot be read)", "-"])
say("a workflow in another repository, in a named workflow", asked({W: "on: push\njobs:\n  r:\n    uses: org/x/.github/workflows/tests.yml@v1\n"}, named=[W]),
    ["-", "line 4: calls org/x/.github/workflows/tests.yml, a workflow in another repository"])

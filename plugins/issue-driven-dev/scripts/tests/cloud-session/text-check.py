#!/usr/bin/env python3
"""What the text of the skills and of references/claude-code-remote-tools.md must agree on (#416).

Usage: text-check.py <plugin root>. Prints ten lines `<what>: [...]`; every list must be empty.
"""
import glob
import re
import sys

ROOT = sys.argv[1]
sys.dont_write_bytecode = True
sys.path.insert(0, ROOT + "/scripts/lib")
import gh_egress_rest  # noqa: E402
import gh_rest  # noqa: E402
import skillblocks  # noqa: E402

PORCELAIN = re.compile(r"\bgh (issue|pr|repo|label|auth|run|release|search|project|workflow) ([a-z-]+)")
# The lines of idd-all that call porcelain and do not run in a cloud session: the auth check that falls back to REST, the
# fork and permission probes (the cloud rule comes before them), the warning of the direct-commit path.
LOCAL_ONLY = ("gh auth status", "IS_FORK_RAW=", 'case "$(gh repo view "$GITHUB_REPO" --json viewerPermission', "DEFAULT_FOR_WARN=")


def read(path):
    with open(f"{ROOT}/{path}", encoding="utf-8") as fh:
        return fh.read()


def code(text):
    """The lines of the fenced shell code, continuations joined, without comments and without lines that only print. A
    `text` block with a tool call counts: it holds the commands to run between the calls (#414)."""
    fenced = [body for _, label, body in skillblocks.fences(text)
              if skillblocks.is_bash(label) or (label == "text" and skillblocks.tool_call(body))]
    for line in re.sub(r"\\\n\s*", " ", "\n".join(fenced)).split("\n"):
        line = re.sub(r"(^|\s)#.*$", "", line)
        if not re.match(r"\s*((echo|printf|abort)\b|local pattern=)", line):   # a pattern to look for is not a call
            yield line


ref = read("references/claude-code-remote-tools.md")
rows = [line for line in ref.split("\n") if line.startswith("|")]

left = []
for path in ("skills/idd-all/SKILL.md", "references/spec-wrapper.md"):
    for line in code(read(path)):
        if PORCELAIN.search(line) and not any(a in line for a in LOCAL_ONLY):
            left.append(f"{path}: {line.strip()[:120]}")
print("porcelain in idd-all's blocks and the spec wrapper:", left)

# a write without --repo goes to whatever remote the current directory has (PR #773 review); `…sh" create` is a command, not prose
bare = []
for path in sorted(glob.glob(ROOT + "/skills/*/SKILL.md")):
    with open(path, encoding="utf-8") as fh:
        for m in re.finditer(r'gh-egress\.sh" (?:create|comment|edit|edit-comment)\b.*', re.sub(r"\\\n\s*", " ", fh.read())):
            if "--repo" not in m.group(0):
                bare.append(path.split("/")[-2] + ": " + m.group(0)[:100])
print("writes of a skill that do not name the repository:", bare)

mapped = {m.group(0) for row in rows for m in PORCELAIN.finditer(row)}
names = {"issue view": gh_rest.ISSUE_FIELDS, "issue list": gh_rest.ISSUE_FIELDS, "pr view": gh_rest.PR_FIELDS,
         "pr list": gh_rest.PR_FIELDS, "repo view": gh_rest.REPO_FIELDS}
forms, fields = set(), set()
for skill in ("idd-issue", "idd-diagnose", "idd-plan", "idd-implement", "idd-verify", "idd-update", "idd-clarify", "idd-list",
              "idd-close", "idd-comment", "idd-edit", "idd-config", "idd-reorganize"):
    for line in code(read(f"skills/{skill}/SKILL.md")):
        for m in PORCELAIN.finditer(line):
            if m.group(0) not in mapped:
                forms.add(f"{skill}: {m.group(0)}")
            wanted = re.search(r"--json[ =]([A-Za-z,]+)", line[m.end():])
            known = names.get(f"{m.group(1)} {m.group(2)}")   # labels and releases have a row of their own
            for name in (wanted.group(1).split(",") if wanted and known else []):
                if name not in known and f"`{name}`" not in ref:
                    fields.add(f"{skill}: {m.group(0)} --json {name}")
print("porcelain forms of the other skills that the reference does not map:", sorted(forms))
print("fields that neither gh-rest.sh nor the reference has:", sorted(fields))

for cmd, want in (("issue-view", gh_rest.ISSUE_FIELDS), ("pr-list", gh_rest.PR_FIELDS), ("repo-view", gh_rest.REPO_FIELDS)):
    row = next(r for r in rows if f"gh-rest.sh {cmd} " in r)
    have = set(re.search(r"fields `([A-Za-z,]+)`", row).group(1).split(","))
    print(f"gh-rest.sh {cmd} fields, reference against code:", sorted(have ^ set(want)))
for verb in ("create", "comment", "edit"):
    line = next(li for li in ref.split("\n") if li.startswith(f"- `{verb}`:"))
    want = {f for f in list(gh_egress_rest.VALUE_FLAGS[verb]) + list(gh_egress_rest.BOOL_FLAGS.get(verb, {})) if f.startswith("--")}
    print(f"gh-egress.sh {verb} flags, reference against code:", sorted(set(re.findall(r"--[a-z-]+", line)) ^ want))

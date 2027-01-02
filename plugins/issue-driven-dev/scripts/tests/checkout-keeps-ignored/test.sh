#!/usr/bin/env bash
# checkout-keeps-ignored — no step of the plugin writes over a file git ignores by changing the branch (#587).
#
# git treats an ignored file as expendable: a checkout of a branch that tracks the same path, and a merge that brings
# it, write over it without a word. `--no-overwrite-ignore` makes both refuse. `git pull` does not take the flag.
# The first half reads every command of the skills, references and scripts; the second runs two of the blocks.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
W=$(git_fixture_mktemp) || exit 1

scan() { # plugin dir → one line per command that changes the branch without the flag, then "read: <commands>"
  python3 - "$1" <<'PY'
import glob, os, re, sys
root = sys.argv[1]
# in a command line: git, its own options, the subcommand (not merge-base, merge-tree, …)
CMD = re.compile(r'\bgit((?:\s+-[Cc]\s+(?:"[^"]*"|\S+))*)\s+(checkout|switch|merge|pull)(?![-\w])([^;&|`)]*)')
# in Python: the subcommand as an argument of a git call
ARG = re.compile(r'"(checkout|switch|merge|pull)"')
seen, bad = 0, []
def command(path, n, text):
    global seen
    for m in CMD.finditer(text):
        sub, rest = m.group(2), m.group(3)
        if sub == "merge" and re.match(r'\s+--(abort|continue|quit)\b', rest):
            continue
        if not re.match(r"""\s+[-A-Za-z0-9"'$<{]""", rest):
            continue    # the words in a sentence
        seen += 1
        if sub in ("pull", "switch") or "--no-overwrite-ignore" not in rest:
            bad.append(f"{os.path.relpath(path, root)}:{n}: {text.strip()[:140]}")
for path in sorted(glob.glob(f"{root}/skills/*/SKILL.md") + glob.glob(f"{root}/references/*.md")):
    fenced = False
    for n, line in enumerate(open(path, encoding="utf-8"), 1):
        if re.match(r'\s*```', line):
            fenced = not fenced
            continue
        if fenced:
            if not line.strip().startswith("#"):
                command(path, n, line)
        else:       # in prose, only a command that names its repository or a branch to type
            for span in re.findall(r'`([^`]+)`', line):
                if re.search(r'\bgit -C |\$|<default>|\bmain\b', span) and not re.search(r'checkout -b\b', span):
                    command(path, n, span)
for path in sorted(glob.glob(f"{root}/scripts/*") + glob.glob(f"{root}/scripts/lib/*")):
    if not path.endswith((".sh", ".py")):
        continue
    lines = open(path, encoding="utf-8").read().split("\n")
    for n, line in enumerate(lines, 1):
        if line.strip().startswith("#"):
            continue
        if path.endswith(".sh"):
            command(path, n, re.sub(r'(?<![\w$])g (?=checkout|merge)', 'git ', line))
        m = ARG.search(line)
        if path.endswith(".py") and m and re.search(r'\bGIT\b|\bgit\(', line) and not re.search(r'"pr", "merge"', line):
            seen += 1
            if "--no-overwrite-ignore" not in line + lines[min(n, len(lines) - 1)]:
                bad.append(f"{os.path.relpath(path, root)}:{n}: {line.strip()[:140]}")
print("\n".join(bad + [f"read: {seen}"]))
PY
}
OUT="$(scan "$PLUGIN")"
assert_eq "every checkout and merge keeps the files git ignores" "" "$(printf '%s\n' "$OUT" | grep -v '^read: ')"
assert_true "the scan found the commands" "[ $(printf '%s\n' "$OUT" | sed -n 's/^read: //p') -ge 20 ]"
mkdir -p "$W/p/skills/x" "$W/p/references" "$W/p/scripts"
printf '```bash\ngit -C "$CWD" checkout -q "$DEFAULT"\ngit merge --ff-only origin/main\ngit pull --ff-only\ngit merge-base a b\ngit checkout --no-overwrite-ignore main\n```\n' > "$W/p/skills/x/SKILL.md"
printf 'run_cmd([GIT, "-C", cwd, "checkout", "-q", default])\n' > "$W/p/scripts/a.py"
assert_eq "the scan tells a command without the flag from one with it" "4 read: 5" \
  "$(scan "$W/p" | grep -vc '^read: ') $(scan "$W/p" | tail -1)"

# spec-example: idd-pr-hitl-modes / a file git ignores is in the way
echo "checkout-keeps-ignored: the blocks, with an ignored file in the way"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
block() { python3 - "$ALL" "$1" <<'PY'
import re, sys
print(next(b for b in re.findall(r'```bash\n(.*?)\n```', open(sys.argv[1], encoding='utf-8').read(), re.S) if sys.argv[2] in b))
PY
}
mkdir "$W/bin"; printf '#!/bin/sh\necho main\n' > "$W/bin/gh"
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/bin/gh"
new() { # → R on idd/5-x; main tracks conf, which is an ignored file here
  R="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$R" -b main; git -C "$R" config user.email d@example.test; git -C "$R" config user.name D
  echo a > "$R/a"; git -C "$R" add a; git -C "$R" commit -qm a; git -C "$R" branch idd/5-x
  echo TEAM > "$R/conf"; git -C "$R" add conf; git -C "$R" commit -qm conf; git -C "$R" update-ref refs/remotes/origin/main HEAD; git -C "$R" checkout -q idd/5-x
  echo conf >> "$R/.git/info/exclude"; echo MINE > "$R/conf"
}
P="$W/plugin"; mkdir -p "$P/scripts"; cp -R "$PLUGIN/scripts/lib" "$P/scripts/lib"; ln -s "$(type -P false)" "$P/scripts/check-ralph-loop.sh"
{ block 'check-ralph-loop.sh'; echo 'echo "WENT ON $PATH_AXIS"'; } > "$W/06.sh"
for sh in bash zsh; do f=(); [ "$sh" = bash ] || f=(-f)
  new
  OUT=$(env -u CLAUDE_CODE_REMOTE PATH="$W/bin:$PATH" CLAUDE_PLUGIN_ROOT="$P" CWD="$R" GITHUB_REPO=o/r N=5 BRANCH=idd/5-x PATH_AXIS=PR INTERACTION=unattended REASON=r GROUP_ISSUES=none \
    "$sh" ${f[@]+"${f[@]}"} "$W/06.sh" 2>&1); rc=$?
  assert_eq "$sh, Step 0.6: it stops on its branch, and the file is as it was" "1|idd/5-x|MINE" "$rc|$(git -C "$R" branch --show-current)|$(cat "$R/conf")"
  refute_grep "$sh, Step 0.6: … and does not go on as a direct commit" "WENT ON" "$OUT"
  assert_grep "$sh, Step 0.6: … git names the file" "conf" "$OUT"
  rm -f "$R/conf"
  OUT=$(env -u CLAUDE_CODE_REMOTE PATH="$W/bin:$PATH" CLAUDE_PLUGIN_ROOT="$P" CWD="$R" GITHUB_REPO=o/r N=5 BRANCH=idd/5-x PATH_AXIS=PR INTERACTION=unattended REASON=r GROUP_ISSUES=none \
    "$sh" ${f[@]+"${f[@]}"} "$W/06.sh" 2>&1)
  assert_eq "$sh, Step 0.6: without it the run goes on from the default branch, and the branch is gone" "WENT ON direct-commit|main|" \
    "$(printf '%s\n' "$OUT" | tail -1)|$(git -C "$R" branch --show-current)|$(git -C "$R" branch --list idd/5-x)"
done
echo "checkout-keeps-ignored: idd-verify checks out the head of a pull request"
ALL="$PLUGIN/skills/idd-verify/SKILL.md"; block '# checkout PR head' > "$W/pr.sh"
block '# Step 0.5 印出的' > "$W/back.sh"
ALL="$PLUGIN/references/external-agent-delegation.md"; block '# Checkout PR head' > "$W/ext.sh"; echo 'echo REVIEWED' >> "$W/ext.sh"
new; OUT=$(cd "$R" && PR=9 GITHUB_REPO=o/r GIT_ALLOW_PROTOCOL=file bash "$W/ext.sh" 2>&1); rc=$?
assert_eq "external-agent-delegation.md: a head that cannot be fetched stops the review" "1|0" "$rc|$(printf '%s\n' "$OUT" | grep -c REVIEWED)"

for sh in bash zsh; do f=(); [ "$sh" = bash ] || f=(-f)
  U="$W/up-$sh/o/r.git"; git_fixture_init "$U" --bare -b main
  new; git -C "$R" push -q "$U" main; HEAD_PR=$(git -C "$R" rev-parse main)
  git --git-dir "$U" update-ref refs/pull/9/head "$HEAD_PR"
  git -C "$R" remote add origin "$W/a-fork.git"; git -C "$R" remote add upstream "$U"   # the clone of a fork
  OUT=$(cd "$R" && PATH="$W/bin:$PATH" PR=9 GITHUB_REPO=o/r "$sh" ${f[@]+"${f[@]}"} "$W/pr.sh" 2>&1); rc=$?
  assert_eq "$sh: a file git ignores that the pull request tracks: it stops, and the file is as it was" "1|MINE|idd/5-x" "$rc|$(cat "$R/conf")|$(git -C "$R" branch --show-current)"
  rm -f "$R/conf"; OUT=$(cd "$R" && PATH="$W/bin:$PATH" PR=9 GITHUB_REPO=o/r "$sh" ${f[@]+"${f[@]}"} "$W/pr.sh" 2>&1); rc=$?
  assert_eq "$sh: without it the head is checked out, from the remote that is the repository" "0|$HEAD_PR" "$rc|$(git -C "$R" rev-parse HEAD)"
  # the restore step runs in another shell: it has what this one printed, and nothing else (#887)
  (cd "$R" && "$sh" ${f[@]+"${f[@]}"} "$W/back.sh" > /dev/null 2>&1); assert_true "$sh: the restore step without its value fails" "[ $? != 0 ]"
  WAS="$(printf '%s\n' "$OUT" | sed -n 's/.* ORIGINAL_BRANCH=//p')"; sed "s|^ORIGINAL_BRANCH='[^']*'|ORIGINAL_BRANCH='$WAS'|" "$W/back.sh" > "$W/back2.sh"
  (cd "$R" && "$sh" ${f[@]+"${f[@]}"} "$W/back2.sh" > /dev/null 2>&1)
  assert_eq "$sh: … and the branch is restored" "idd/5-x" "$(git -C "$R" branch --show-current)"
  # a pull request on top of another one: its diff starts at the branch below it, so BASE_SHA does too (#887)
  git -C "$R" checkout -q -b lower main; echo l > "$R/lower"; git -C "$R" add lower; git -C "$R" commit -qm lower; LOWER=$(git -C "$R" rev-parse HEAD)
  git -C "$R" checkout -q -b upper; echo u > "$R/upper"; git -C "$R" add upper; git -C "$R" commit -qm upper; UPPER=$(git -C "$R" rev-parse HEAD)
  git -C "$R" checkout -q lower; echo l2 > "$R/lower"; git -C "$R" commit -qam "lower goes on"; git -C "$R" push -q "$U" lower; git -C "$R" push -q "$U" upper:refs/pull/9/head -f
  git -C "$R" checkout -q idd/5-x; rm -f "$R/conf"; git -C "$R" branch -q -D lower upper
  printf '#!/bin/sh\ncase "$*" in *baseRefName*) echo "$PR_ON" ;; esac\n' > "$W/bin/gh"
  OUT=$(cd "$R" && PATH="$W/bin:$PATH" PR_ON=lower PR=9 GITHUB_REPO=o/r "$sh" ${f[@]+"${f[@]}"} "$W/pr.sh" 2>&1); rc=$?
  assert_eq "$sh: a stacked pull request: the base is where it left the branch below it" "0|BASE_SHA=$LOWER FROZEN_SHA=$UPPER ORIGINAL_BRANCH=idd/5-x" "$rc|$(printf '%s\n' "$OUT" | grep '^BASE_SHA=')"
  git -C "$R" checkout -q idd/5-x; OUT=$(cd "$R" && PATH="$W/bin:$PATH" PR_ON=none PR=9 GITHUB_REPO=o/r "$sh" ${f[@]+"${f[@]}"} "$W/pr.sh" 2>&1); rc=$?
  assert_eq "$sh: … a base that cannot be fetched stops it, on the branch it was on" "1|idd/5-x" "$rc|$(git -C "$R" branch --show-current)"
  printf '#!/bin/sh\necho main\n' > "$W/bin/gh"
done
print_summary "checkout-keeps-ignored"

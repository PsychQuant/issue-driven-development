#!/usr/bin/env bash
# Test: a commit lookup for issue N finds the commits that reference #N, and no others (#348).
#
# `git log --grep="#$NUMBER"` is a substring match: `#10` found `#107`, `#100`, `x#100` and `owner/repo#10`, so a
# Current Status listed another issue's commit, the verify diff range took in other commits, and the semantic gate of
# idd-close was satisfied by another issue's commit. Every lookup now takes its pattern from scripts/issue-ref.py, the
# git form of the rule in scripts/lib/issuerefs.py (references/pr-issue-matching.md), and runs `git log -E --grep`.
#
# Checks: (a) the pattern against a throwaway repository's commits; (b) --then; (c) what the script refuses;
# (d) close-final-state.py reads the pattern as an extended expression; (e) no skill, reference, rule or script
# runs an unbounded `--grep` on `#<number>` (one named exception); (f) the PR↔issue check of idd-verify compares
# whole lines; (g) the range of idd-verify; (h) the issue's own repository in front of the number (#993): a commit
# that says `owner/repo#42` in `owner/repo` was not found, and idd-close skipped its check of the checklist; (i) the same
# when the repository was renamed and the configured name is the old one.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
REF="$PLUGIN/scripts/issue-ref.py"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup

R="$(git_fixture_mktemp)" || exit 1
WD="$(git_fixture_mktemp)" || exit 1
WORK_OUT="$WD/out"
git_fixture_init "$R" -b main
git -C "$R" config user.email t@t.t
git -C "$R" config user.name t
commit() { git -C "$R" commit -q --allow-empty -m "$1"; }
commit "fix: the parser (#10)"
commit "Refs #10 in a subject"
commit "#10 at the start"
commit "ends with #10."
commit $'feat: several lines\n\nfirst line\nRefs #10\nlast line'
commit "bestASR #107 unrelated"
commit "x#100 glued"
commit "cross-repo PsychQuant/other#10 mention"
commit "another repo#10 mention"
commit "a different issue #1000"
commit "only #1"
commit "feat: a scope (#5 scope 2)"
commit "feat: another (#55 scope 2)"
found() { # $1 = issue number, [$2 = --then text] → the subjects git finds, sorted
  local re
  if [ $# -ge 2 ]; then re="$(python3 -I "$REF" --then "$2" "$1")" || return 1
  else re="$(python3 -I "$REF" "$1")" || return 1; fi
  git -C "$R" log -E --grep="$re" --format=%s | LC_ALL=C sort
}

# ── (a) the bounded rule ────────────────────────────────────────────────────
# spectra-scenario: idd-existing-work-lookup / A smaller issue number / which commits reference issue 10
GOT="$(found 10)"
for s in "fix: the parser (#10)" "Refs #10 in a subject" "#10 at the start" "ends with #10." "feat: several lines"; do
  assert_grep "#10 finds: $s" "$s" "$GOT"
done
for s in "bestASR #107 unrelated" "x#100 glued" "cross-repo PsychQuant/other#10 mention" "another repo#10 mention" "a different issue #1000"; do
  refute_grep "#10 does not find: $s" "$s" "$GOT"
done
assert_eq "#10 finds exactly five commits" 5 "$(printf '%s\n' "$GOT" | grep -c .)"
assert_eq "#1 finds only the commit that names #1" "only #1" "$(found 1)"
assert_eq "the old substring lookup found more (control)" 10 "$(git -C "$R" log --grep="#10" --format=%s | grep -c .)"

# ── (b) --then: a literal after the number ──────────────────────────────────
assert_eq "--then ' scope' finds #5 scope, not #55 scope" "feat: a scope (#5 scope 2)" "$(found 5 " scope")"
python3 -I "$REF" --then "1x" 5 > "$WORK_OUT" 2>/dev/null; RC=$?
assert_eq "--then that starts with a digit is refused (it would extend the number)" 2 "$RC"

# ── (c) what is not an issue number ─────────────────────────────────────────
for bad in "" 0 07 abc 1e3 -5 1234567890 "10 11"; do
  python3 -I "$REF" "$bad" > "$WORK_OUT" 2>/dev/null; RC=$?
  assert_eq "not an issue number '$bad': exit 2" 2 "$RC"
  assert_eq "… and nothing on stdout (an empty --grep would match every commit)" "" "$(cat "$WORK_OUT")"
done
python3 -I "$REF" > "$WORK_OUT" 2>/dev/null; assert_eq "no argument: exit 2" 2 $?

# ── (d) close-final-state.py takes the pattern as an extended expression ─────
OUT="$(python3 -I "$PLUGIN/scripts/close-final-state.py" --grep "$(python3 -I "$REF" 10)" --cwd "$R" 2>&1)"; RC=$?
assert_eq "close-final-state.py runs with the bounded pattern" 0 "$RC"
assert_true "close-final-state.py passes -E to git log" "grep -qE '\"-E\"|-E' '$PLUGIN/scripts/close-final-state.py'"

# ── (e) no unbounded lookup left ─────────────────────────────────────────────
# `--grep` with `#` followed by a shell or Python value (#$N, #${N}, #{n}), or by the N of a text: that is the old, unbounded
# form. The documents and the main specs are read too: one of each still named it (#993). No exception.
UNBOUNDED='--grep[= ]+"?#(\$|\{|N)'
HITS="$(cd "$PLUGIN/../.." && grep -rnIE --exclude-dir=__pycache__ -- "$UNBOUNDED" README.md docs openspec/specs plugins/issue-driven-dev/README.md \
  plugins/issue-driven-dev/skills plugins/issue-driven-dev/references plugins/issue-driven-dev/rules plugins/issue-driven-dev/scripts 2>/dev/null \
  | grep -v '/tests/' || true)"
assert_eq "no unbounded --grep on #<number> in skills, references, rules, scripts, documents or main specs" "" "$HITS"
assert_eq "the guard sees the old forms (control)" 2 "$(printf '%s\n' 'git log --grep="#$N"' 'git log --grep "#N"' | grep -cE -- "$UNBOUNDED")"
assert_grep "scripts/marketplace-members.py takes the bounded pattern from the module" "issuerefs.git_ere" "$(cat "$PLUGIN/scripts/marketplace-members.py")"
for f in skills/idd-update/SKILL.md skills/idd-close/SKILL.md skills/idd-issue/SKILL.md skills/idd-verify/SKILL.md \
         skills/idd-all-chain/SKILL.md skills/idd-report/SKILL.md; do
  assert_grep "$f takes its pattern from issue-ref.py" "scripts/issue-ref.py" "$(cat "$PLUGIN/$f")"
done
assert_grep "scripts/reorganize-downstream.py, the command of idd-reorganize, takes its pattern from issue-ref.py (#959)" '"issue-ref.py"' "$(cat "$PLUGIN/scripts/reorganize-downstream.py")"
assert_grep "… and hands it each name of the repository (#993)" '"issue-ref.py"), "--repo", name,' "$(cat "$PLUGIN/scripts/reorganize-downstream.py")"
# #993: each of them says which repository the issue lives in; without it `owner/repo#N` of that repository is missed.
CALLS="$(cd "$PLUGIN" && grep -rn 'scripts/issue-ref\.py" ' skills references rules)"
assert_eq "every call of issue-ref.py in a skill or a reference passes --repo" "" "$(printf '%s\n' "$CALLS" | grep -v -- '--repo ' || true)"
assert_true "… and the calls were there to look at (control)" '[ "$(printf "%s\n" "$CALLS" | grep -c .)" -ge 12 ]'
assert_grep "the evidence check of an idd-comment reply names the repository too" 'scripts/issue-ref.py --repo <OWNER/REPO> N' \
  "$(grep -F 'R2 — verify-before-claim gate' "$PLUGIN/skills/idd-comment/SKILL.md")"
assert_grep "… so does the summary idd-close --retroactive writes" 'scripts/issue-ref.py --repo <OWNER/REPO> N' \
  "$(grep -F '| Step 2 draft |' "$PLUGIN/skills/idd-close/SKILL.md")"
assert_grep "… and the summaries of a cluster close" 'scripts/issue-ref.py --repo <OWNER/REPO> N' \
  "$(grep -F '| `idd-close` |' "$PLUGIN/references/batch-and-cluster.md")"
for f in marketplace-members.py ic-stale.py no-repo-change.py; do
  assert_grep_re "scripts/$f hands the repository to git_ere" 'issuerefs\.git_ere\(.*repo=' "$(cat "$PLUGIN/scripts/$f")"
done
# … and nobody builds the pattern by hand: `#<number>` with "no digit follows" in an ERE stands only in the module. The
# jq filters of pull request bodies write the number as \($n) and are not this pattern (references/pr-issue-matching.md).
# -I and --exclude-dir: text files only, not the compiled copies that running the scripts leaves. 2>&1: one grep reports a
# match in such a file on stderr, another (macOS) on stdout; the check is to see both.
OWN_PATTERNS='#(%[ds]|\$\{?[A-Za-z_]+\}?)\(\[\^0-9\]'
assert_eq "no skill, reference or script builds the commit pattern itself" "" \
  "$(cd "$PLUGIN" && grep -rnIE --exclude-dir=__pycache__ -- "$OWN_PATTERNS" skills references rules scripts 2>&1 | grep -v -e '/tests/' -e '^scripts/lib/issuerefs\.py:' || true)"
assert_eq "… the guard sees the two forms that were built by hand (control)" 2 \
  "$(printf '%s\n' 'RE="(^|[^a])(o/r)?#${NUMBER}([^0-9]|\$)"' '"(^|[^a])%s#%d([^0-9]|$)" % (own, n)' | grep -cE -- "$OWN_PATTERNS")"

# spectra-scenario: idd-existing-work-lookup / Another issue's commit came last
# ── (g) the range idd-verify reviews when no input is given: the issue's commits, or nothing ─────────────────────
# A count of matches turned into HEAD~N..HEAD reviewed other commits when the issue's commits were not the last ones.
newrepo() { local d; d="$(git_fixture_mktemp)" || return 1; git_fixture_init "$d" -b main; git -C "$d" config user.email t@t.t
  git -C "$d" config user.name t; git -C "$d" commit -q --allow-empty -m "base"; git -C "$d" branch -q base; printf '%s' "$d"; }
rng() { ( cd "$1" && python3 -I "$REF" --range --base base "$2" ) 2>"$WD/rng.err"; }
G1="$(newrepo)" || exit 1
git -C "$G1" commit -q --allow-empty -m "other work (#7)"; git -C "$G1" commit -q --allow-empty -m "fix: one (#10)"
git -C "$G1" commit -q --allow-empty -m $'more\n\nRefs #10'
assert_eq "the issue's commits are the last two: HEAD~2..HEAD" "HEAD~2..HEAD" "$(rng "$G1" 10)"
G2="$(newrepo)" || exit 1
git -C "$G2" commit -q --allow-empty -m "fix: the one for issue ten (#10)"; git -C "$G2" commit -q --allow-empty -m "later work (#107)"
OUT="$(rng "$G2" 10)"; RC=$?
assert_eq "the commit of #10 is not the last one: exit 3" 3 "$RC"
assert_eq "… and no range is printed (HEAD~1..HEAD would review the #107 commit)" "" "$OUT"
assert_grep "… and it says to name the input" "--commits" "$(cat "$WD/rng.err")"
assert_eq "no commit of the issue: nothing printed, exit 0" "0|" "$(rng "$G1" 55; printf '%s|' "$?")$(rng "$G1" 55)"
( cd "$G1" && python3 -I "$REF" --range --base base 0 ) >/dev/null 2>&1; assert_eq "--range with a number that is not one: exit 2" 2 $?
( cd "$G1" && python3 -I "$REF" --range --base no-such-ref 10 ) >/dev/null 2>&1; assert_eq "--range with a base git cannot read: exit 1" 1 $?
assert_grep "idd-verify Step 0.5 takes its range from issue-ref.py --range" "issue-ref.py\" --range" "$(cat "$PLUGIN/skills/idd-verify/SKILL.md")"
refute_grep "idd-verify Step 0.5 no longer turns a count into HEAD~N" 'N>0  → 本地 mode HEAD~N..HEAD' "$(cat "$PLUGIN/skills/idd-verify/SKILL.md")"
assert_eq "no skill or reference makes the range of an issue from a count of its commits" "" \
  "$(cd "$PLUGIN" && grep -rnE -- 'N>0 +→|[Cc]ount (Refs|commits)' skills references || true)"

# ── (h) the issue's own repository in front of the number (#993) ─────────────────────────────────────────────────────
# spectra-scenario: idd-existing-work-lookup / The issue's own repository is written in front / which commits reference issue 20 of acme/my.repo
OWN=(--repo acme/my.repo)
FULL=("the full form (acme/my.repo#20)" "other letter case (Acme/My.Repo#20)" "acme/my.repo#20 at the start" "ends with acme/my.repo#20.")
OTHER=("another owner (other/my.repo#20)" "another name (acme/myXrepo#20)" "a longer owner (x-acme/my.repo#20)"
       "a longer path (github.com/acme/my.repo#20)" "a dot in front (.acme/my.repo#20)" "a longer number (acme/my.repo#200)"
       "the name alone (my.repo#20)")
H="$(newrepo)" || exit 1
for m in "${FULL[@]}" $'on a later line\n\nfirst line\nRefs acme/my.repo#20\nlast line' "the short form (#20)" "${OTHER[@]}" \
         "a scope (acme/my.repo#21 scope 2)" "another word (acme/my.repo#21 SCOPE 2)" "no scope (acme/my.repo#21)"; do
  git -C "$H" commit -q --allow-empty -m "$m"
done
look() { # the arguments of issue-ref.py → the subjects git finds in $H
  local re; re="$(python3 -I "$REF" "$@" 2>/dev/null)" && [ -n "$re" ] || { echo "no pattern"; return 1; }
  git -C "$H" log -E --grep="$re" --format=%s
}
GOT="$(look "${OWN[@]}" 20)"
for s in "${FULL[@]}" "on a later line" "the short form (#20)"; do assert_grep "--repo acme/my.repo finds: $s" "$s" "$GOT"; done
for s in "${OTHER[@]}"; do refute_grep "--repo acme/my.repo does not find: $s" "$s" "$GOT"; done
assert_eq "… six commits in all" 6 "$(printf '%s\n' "$GOT" | grep -c .)"
assert_eq "without --repo only the short form is found, as before" "the short form (#20)" "$(look 20)"
assert_eq "… and the pattern is the one of before, to the letter" '(^|[^A-Za-z0-9_/-])#20([^0-9]|$)' "$(python3 -I "$REF" 20)"
assert_eq "--repo with --then: the text follows the number, in its own letter case" "a scope (acme/my.repo#21 scope 2)" "$(look "${OWN[@]}" --then " scope" 21)"
assert_eq "… in either order" "a scope (acme/my.repo#21 scope 2)" "$(look --then " scope" "${OWN[@]}" 21)"
# the patterns git gets and the ones pull request bodies are read with (lib/issueprs.py) say the same about every message
AGREE="$(python3 -I - "$PLUGIN/scripts/lib" "$H" <<'PY'
import subprocess, sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import issueprs, issuerefs
git = lambda *a: subprocess.run(["git", "-C", sys.argv[2], *a], capture_output=True, text=True, check=True).stdout
ids = git("log", "--format=%H").split()
for own in (None, "acme/my.repo"):
    hits = set(git("log", "-E", "--grep=" + issuerefs.git_ere(20, repo=own), "--format=%H").split())
    for i in ids:
        text = git("log", "-1", "--format=%B", i)
        other = bool(issueprs.reference(20).search(text) or (own and issueprs.reference(20, own).search(text)))
        if other != (i in hits):
            print("differs", own, text.split("\n")[0])
print("compared", len(ids))
PY
)"
assert_eq "the git form and the form for pull requests agree on every message" "compared 17" "$AGREE"

# spectra-scenario: idd-existing-work-lookup / The issue's own repository is written in front / what issue-ref.py takes as a repository
WANT="$(python3 -I "$REF" "${OWN[@]}" 20 2>/dev/null)"; GOT="$(python3 -I "$REF" --repo github.com/acme/my.repo 20 2>/dev/null)"
assert_eq "--repo HOST/OWNER/REPO: the pattern of OWNER/REPO" "$WANT" "${GOT:-no pattern}"
refused() { # label, the arguments → exit 2, nothing on stdout, and stderr names --repo
  local label="$1"; shift
  python3 -I "$REF" "$@" > "$WORK_OUT" 2>"$WD/err"; assert_eq "$label: exit 2" 2 $?
  assert_eq "… and nothing on stdout" "" "$(cat "$WORK_OUT")"
  assert_grep "… and the message names --repo" "--repo" "$(cat "$WD/err")"
}
refused "--repo without a value" --repo
refused "--repo and no number" --repo acme/my.repo
refused "--repo twice" --repo acme/my.repo --repo acme/my.repo 20
for bad in "" acme a/b/c/d "a b/c" "acme/my.repo " "acme/.." "./x" "acme/my.repo)|(" "https://github.com/acme/my.repo"; do
  refused "--repo '$bad'" --repo "$bad" 20
  refused "--range with --repo '$bad'" --range --base HEAD --repo "$bad" 20
done
SECRET=not-to-be-shown; AT=@
refused "--repo with a credential in it" --repo "https://x-access-token:$SECRET${AT}github.com/acme/my.repo" 20
refute_grep "… and the message does not show the value" "$SECRET" "$(cat "$WD/err")"

# spectra-scenario: idd-existing-work-lookup / An earlier commit names the issue with its repository in front / the range of a branch that uses both forms
both() { # two subjects → a repository with them after the branch base
  local d; d="$(newrepo)" || return 1
  git -C "$d" commit -q --allow-empty -m "$1"; git -C "$d" commit -q --allow-empty -m "$2"; printf '%s' "$d"; }
own_rng() { ( cd "$1" && python3 -I "$REF" --range --base base "${OWN[@]}" 10 ) 2>"$WD/rng.err"; }
B1="$(both "fix: one (acme/my.repo#10)" "fix: two (#10)")" || exit 1
assert_eq "the first commit has the repository in front, the second not: both are in the range" "HEAD~2..HEAD" "$(own_rng "$B1")"
assert_eq "… without --repo the first one is left out, and nothing says so (control: the defect)" "HEAD~1..HEAD" "$(rng "$B1" 10)"
# the options come before N, in any order
for order in "--range --base base --repo acme/my.repo" "--range --repo acme/my.repo --base base" "--base base --range --repo acme/my.repo" \
             "--base base --repo acme/my.repo --range" "--repo acme/my.repo --range --base base" "--repo acme/my.repo --base base --range"; do
  assert_eq "… in the order $order N too" "HEAD~2..HEAD" "$(cd "$B1" && python3 -I "$REF" $order 10 2>/dev/null)"
done
refused "--repo behind the number" 20 --repo acme/my.repo
B2="$(both "fix: one (acme/my.repo#10)" "fix: two (Acme/My.Repo#10)")" || exit 1
assert_eq "both have the repository in front: both are in the range" "HEAD~2..HEAD" "$(own_rng "$B2")"
B3="$(both "fix: one (acme/my.repo#10)" "later (other/my.repo#10)")" || exit 1
OUT="$(own_rng "$B3")"; RC=$?
assert_eq "#10 of another repository came last: exit 3, no range" "3:" "$RC:$OUT"

# ── (i) the repository was renamed: the configured name is the old one, the commits say the current one (#993) ───────
# spectra-scenario: idd-existing-work-lookup / The repository was renamed / the commits of an issue after a rename
mkdir -p "$WD/bin"   # a gh that answers as GitHub does for o/old after the rename
printf '%s\n' '#!/usr/bin/env bash' 'echo "{\"full_name\":\"n/new\"}"' > "$WD/bin/gh"; chmod +x "$WD/bin/gh"
RN="$(both "fix: one (n/new#7)" "fix: two (#7)")" || exit 1; RO="$(both "fix: one (o/old#7)" "fix: two (#7)")" || exit 1
for d in "$RN" "$RO"; do git -C "$d" update-ref refs/remotes/origin/main base; done
as_written() { # lines of a skill, [a repository] → what they print with the old name as the configured one
  ( cd "${2:-$RN}" && PATH="$WD/bin:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" GITHUB_REPO=o/old NUMBER=7 DEFAULT_BRANCH=main bash -c "$1" ) 2>"$WD/err"; }
V_LINES="$(awk '/^ +a\. .*(CUR|RANGE)=/{f=1} f{l=$0; sub(/^ +(a\. )?/, "", l); print l} f&&/RANGE=/{exit}' "$PLUGIN/skills/idd-verify/SKILL.md")"
assert_eq "idd-verify Step 0.5: both commits are in the range" "HEAD~2..HEAD" "$(as_written "$V_LINES"$'\n''printf %s "$RANGE"')"
R_LINES="$(awk '/^```bash/{b=""; next} {b=b $0 "\n"} /^git log --all/{printf "%s", b; exit}' "$PLUGIN/skills/idd-report/SKILL.md")"
assert_eq "idd-report: both commits are listed" "fix: two (#7)
fix: one (n/new#7)" "$(as_written "$R_LINES" | cut -d' ' -f2-)"
# the limit the requirement names: under the new name a commit with the old name in front is not found
assert_eq "idd-verify Step 0.5: a commit with the old name in front is not in the range" "HEAD~1..HEAD" "$(as_written "$V_LINES"$'\n''printf %s "$RANGE"' "$RO")"
assert_eq "idd-report: … nor is it listed" "fix: two (#7)" "$(as_written "$R_LINES" "$RO" | cut -d' ' -f2-)"

# ── (f) idd-verify's PR↔issue check compares whole lines ─────────────────────
V="$(cat "$PLUGIN/skills/idd-verify/SKILL.md")"
refute_grep "idd-verify: no substring check of #ISSUE against the PR's refs" 'grep -q "#$ISSUE"' "$V"
assert_grep "idd-verify: a whole-line check instead" 'grep -qx "#$ISSUE"' "$V"
assert_true "a whole-line check does not take #107 for #10" '! printf "#107\n" | grep -qx "#10"'
assert_true "… and takes #10" 'printf "#10\n" | grep -qx "#10"'

print_summary "commit-issue-ref"

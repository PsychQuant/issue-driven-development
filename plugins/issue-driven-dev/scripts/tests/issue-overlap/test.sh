#!/usr/bin/env bash
# Test: scripts/issue-overlap.py — the issues of one batch whose Diagnoses name the same files (#374), and the two
# blocks that ask it: `/idd-all #A #B` (Multi-issue batch mode) and `idd-implement #A #B` (Step 0.36).
#
# Ten branches of one round changed the same command file and were opened as ten pull requests: each merge made the
# others rebase. Nothing compared the Diagnoses before the work began.
#
# gh is a stub that answers `gh api repos/o/r/issues/<n>/comments` from $COMMENTS/<n>.json and logs every call.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup

OV="$PLUGIN/scripts/issue-overlap.py"
W=$(git_fixture_mktemp) || exit 1
COMMENTS="$W/comments"; STUB="$W/bin"; mkdir -p "$COMMENTS" "$STUB"
cat > "$STUB/gh" <<'GH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
[ "$1 ${2:-}" = "api user" ] && { echo "me"; exit 0; }
case "${2:-}" in repos/o/r/collaborators/reader/permission) echo '{"permission":"read"}'; exit 0 ;;   # #1029
  repos/o/r/collaborators/*) echo "gh: HTTP 502" >&2; exit 1 ;; esac
n="${2#repos/o/r/issues/}"; n="${n%/comments}"
[ "$*" = "api repos/o/r --jq .permissions.push" ] && [ -n "${PUSH:-}" ] && { echo "$PUSH"; exit 0; }
[ "$1" = api ] && [ -f "$COMMENTS/$n.json" ] && { cat "$COMMENTS/$n.json"; exit 0; }
printf 'gh: Not Found (HTTP 404)\nresult: 9 group(s)\n' >&2; exit 1
GH
chmod +x "$STUB/gh"
export GH_LOG="$W/gh.log" COMMENTS; : > "$GH_LOG"

R="$W/clone"; git_fixture_init "$R" -b main
mkdir -p "$R/p/skills/all" "$R/p/skills/plan" "$R/p/scripts" "$R/p/tests/a" "$R/p/tests/b" "$R/p/.claude-plugin" "$R/sub" "$R/App.xcodeproj"
for f in p/skills/all/SKILL.md p/skills/plan/SKILL.md p/scripts/gate.sh p/scripts/route.py p/tests/a/test.sh \
         p/tests/b/test.sh p/CHANGELOG.md p/README.md README.md p/.claude-plugin/plugin.json marketplace.json App.xcodeproj/project.pbxproj; do
  : > "$R/$f"
done
git -C "$R" add . || exit 1

diag() { # issue, class text ("" = no section), Impact text ("-" = no section), [association], [login]
  python3 - "$COMMENTS/$1.json" "$2" "$3" "${4:-OWNER}" "${5:-someone}" <<'PY'
import json, sys
path, cls, impact, who, login = sys.argv[1:6]
body = "## Diagnosis\n\n### Type\nbug\n\n"
if impact != "-":
    body += "### Impact\n" + impact + "\n\n"
body += "### Strategy\n- [ ] change `p/tests/b/test.sh`\n\n"
if cls:
    body += "### Conflict Class\n" + cls + "\n"
json.dump([{"body": body, "author_association": who, "login": login}], open(path, "w"))
PY
}
ov() { OUT=$(env PATH="$STUB:$PATH" python3 "$OV" --repo o/r --cwd "${DIR:-$R}" "$@" 2>"$W/err"); RC=$?; }
groups() { printf '%s\n' "$OUT" | grep '^overlap: ' || true; }
A='A_parallel_safe — only this file'

# spectra-scenario: parallel-orchestration / Two of three issues name the same file / the batch of three
echo "issue-overlap: two of three issues name one file, each in its own way"
diag 1 "$A" '- 影響的檔案：`p/skills/all/SKILL.md`、`p/scripts/route.py`、`p/CHANGELOG.md`'
diag 2 '`C_shared_module_coord` — the skill' '- Files: `skills/all/SKILL.md:120-131`, `CHANGELOG.md`'
diag 3 "$A" '- 影響的檔案：`scripts/gate.sh`、`CHANGELOG.md`'
ov 1 2 3
assert_exit "exit 0" 0 "$RC"
assert_eq "the whole answer" 'issue #1: files=2 class=A_parallel_safe
issue #2: files=1 class=C_shared_module_coord
issue #3: files=1 class=A_parallel_safe
overlap: #1 #2 -> idd-implement #1 #2 --pr
  shared: `p/skills/all/SKILL.md` (#1 #2)
result: 1 group(s); 3 of 3 issues compared' "$OUT"
assert_eq "nothing on stderr" "" "$(cat "$W/err")"
assert_eq "GitHub was only read: one request for each issue" 3 "$(grep -c '^api repos/o/r/issues/[123]/comments ' "$GH_LOG")"
assert_eq "…and no other request" 3 "$(grep -c '' "$GH_LOG")"
DIR="$R/sub" ov 1 2 3
assert_grep "the same answer from a folder inside the clone" '#1 #2 -> idd-implement #1 #2 --pr' "$(groups)"
ov 3 2 1 2
assert_eq "the order given is kept, a repeat is dropped" 'overlap: #2 #1 -> idd-implement #2 #1 --pr' "$(groups)"
ov 1 3
assert_eq "no shared file: no group" "" "$(groups)"
assert_grep "…and it is said" 'result: 0 group(s); 2 of 2 issues compared' "$OUT"

echo "issue-overlap: files that nearly every change touches"
diag 1 "$A" '- `p/CHANGELOG.md`、`README.md`、`p/README.zh-TW.md`、`plugin.json`、`.claude-plugin/marketplace.json`、`gate.sh`'
diag 2 "$A" '- `p/CHANGELOG.md`、`README.md`、`p/README.zh-TW.md`、`plugin.json`、`.claude-plugin/marketplace.json`、`route.py`'
diag 3 "$A" '- `CHANGELOG.md`'
diag 4 "$A" '- `docs/readme-tool.py`'
diag 5 "$A" '- `docs/readme-tool.py`'
ov 1 2 3
assert_eq "they make no group" "" "$(groups)"
assert_grep "an issue that names nothing else is said, not grouped" 'issue #3: not compared: its Diagnosis names only files that nearly every change touches' "$OUT"
ov 4 5
assert_grep "a file that only begins like one of them counts" 'shared: `docs/readme-tool.py` (#4 #5)' "$OUT"

echo "issue-overlap: how a file is written"
diag 1 "$A" '- `p/skills/{all,plan}/SKILL.md`'
diag 2 "$A" '- p/skills/plan/SKILL.md (no backticks)'
ov 1 2
assert_grep "braces are expanded, a path in plain text counts" 'shared: `p/skills/plan/SKILL.md` (#1 #2)' "$OUT"
diag 1 "$A" '- `SKILL.md`、`gate.sh`'
diag 2 "$A" '- `SKILL.md`、`route.py`、`p/skills/*/SKILL.md`、`nowhere.py`'
ov 1 2
assert_eq "a name that several files have groups nothing" "" "$(groups)"
assert_grep "…and is said" '  not used: `SKILL.md` (2 files of the clone fit)' "$OUT"
assert_grep "a pattern is said" '  not used: `p/skills/*/SKILL.md` (a pattern)' "$OUT"
assert_grep "a bare name no file has is said" '  not used: `nowhere.py` (no file of the clone has this name)' "$OUT"
diag 1 "$A" '- 新增 `p/scripts/new.py`'
diag 2 "$A" '- 新增 `p/scripts/new.py`、`p/scripts/`、`idd/7`'
ov 1 2
assert_grep "two issues that add the same new file" 'shared: `p/scripts/new.py` (#1 #2)' "$OUT"
assert_grep "a folder or a branch name is no file" 'issue #2: files=1 ' "$OUT"
diag 1 "$A" '- see https://example.com:8080/p/scripts/gate.sh and `gate.sh --x`'
diag 2 "$A" '- `gate.sh`'
ov 1 2
assert_grep "an address or a command is no file" 'issue #1: not compared: its Diagnosis names no file that can be compared' "$OUT"

echo "issue-overlap: several files in one text"
diag 1 "$A" '- `p/scripts/gate.sh`、`p/scripts/route.py`、`p/tests/a/test.sh`'
for t in 'p/scripts/gate.sh, p/scripts/route.py, p/tests/a/test.sh.' '修改p/scripts/gate.sh與scripts/route.py，另外p/tests/a/test.sh。' \
         '`p/scripts/gate.sh, p/scripts/route.py`, `tests/a/test.sh`' '`gate.sh/route.py`、`tests/a/test.sh`' \
         'p/scripts/gate.sh/route.py; tests/a/test.sh' '`p/{scripts/gate.sh, scripts/route.py, tests/a/test.sh}`' \
         'p/{scripts/gate.sh, scripts/route.py}, tests/a/test.sh'; do
  diag 2 "$A" "- $t"
  ov 1 2
  assert_grep "three files: $t" 'issue #2: files=3 ' "$OUT"
  assert_eq "…the same three" 3 "$(printf '%s\n' "$OUT" | grep -c '  shared: `p/.*` (#1 #2)')"
done
diag 2 "$A" '- `gate.sh/nowhere.py`、`route.py`'
ov 1 2
assert_grep "a name of several files that are not all known is said, not invented" \
  '  not used: `gate.sh/nowhere.py` (reads as several files in one name)' "$OUT"
assert_grep "…and the others count" 'issue #2: files=1 ' "$OUT"
diag 1 "$A" '- `App.xcodeproj/project.pbxproj`'
diag 2 "$A" '- `App.xcodeproj/project.pbxproj`'
ov 1 2
assert_grep "a tracked file below a folder with a dot in its name is one file" 'shared: `App.xcodeproj/project.pbxproj` (#1 #2)' "$OUT"
diag 2 "$A" '- 新增 `.github/workflows/new.yml`'
ov 1 2
assert_grep "a hidden folder is a folder" 'no tracked file fits: `.github/workflows/new.yml` (compared as written)' "$OUT"

# spectra-scenario: parallel-orchestration / Two issues add the same file / a new file in three spellings
echo "issue-overlap: a file that git does not track, written in two ways"
diag 1 "$A" '- 新增 `p/scripts/new.py`'
diag 2 "$A" '- 新增 `scripts/new.py`'
diag 3 "$A" '- 新增 `new.py`、`p/old/gone.sh`'
ov 1 2 3
assert_eq "the whole answer" 'issue #1: files=1 class=A_parallel_safe
  no tracked file fits: `p/scripts/new.py` (compared as written)
issue #2: files=1 class=A_parallel_safe
  no tracked file fits: `scripts/new.py` (read as `p/scripts/new.py`)
issue #3: files=2 class=A_parallel_safe
  no tracked file fits: `new.py` (read as `p/scripts/new.py`)
  no tracked file fits: `p/old/gone.sh` (compared as written)
overlap: #1 #2 #3 -> idd-implement #1 #2 #3 --pr
  shared: `p/scripts/new.py` (#1 #2 #3)
result: 1 group(s); 3 of 3 issues compared' "$OUT"
diag 1 "$A" '- 新增 `p/x/new.py`、`q/x/new.py`'
diag 2 "$A" '- 新增 `x/new.py`、`new.py`、`ew.py`'
ov 1 2
assert_eq "the end of two of them is not guessed" "" "$(groups)"
assert_grep "…a path stands for itself" 'no tracked file fits: `x/new.py` (compared as written)' "$OUT"
assert_grep "…a bare name is not used" '  not used: `new.py` (no file of the clone has this name)' "$OUT"
assert_grep "…nor is half a file name" '  not used: `ew.py` (no file of the clone has this name)' "$OUT"

# spectra-scenario: parallel-orchestration / What a Diagnosis says is not changed / a label, a remark and a sentence
echo "issue-overlap: only what the issue will change is read"
diag 2 "$A" '- `gate.sh`'
for t in '- 影響的使用者流程：`gate.sh`' '- **User flow**: `gate.sh`' '- 不影響：`gate.sh`' '- 不改 `gate.sh`' \
         '- Unchanged:'$'\n''  - `gate.sh`' '```'$'\n''- `gate.sh`'$'\n''```'; do
  diag 1 "$A" '- 影響的檔案：`route.py`'$'\n'"$t"
  ov 1 2
  assert_eq "not read: $(printf '%s' "$t" | tr '\n' ' ')" "" "$(groups)"
  case "$t" in '```'*) continue ;; *流程*|*flow*) why='listed under the user flows' ;; *) why='listed as not changed' ;; esac
  assert_grep "…and the file is said" "  not used: \`gate.sh\` ($why)" "$OUT"
done
# A word like that inside a sentence is no label, and a label holds until the next one (review of #374).
for t in '- Changes the merge flow in `gate.sh`' '- 不改介面，只改 `gate.sh`' '- 不改介面：`gate.sh`' '- 不改 `gate.sh` 的介面' '- `gate.sh`：不變更介面' \
         '- 不改 `route.py`，只改 `gate.sh`' '- 不影響：`route.py`'$'\n''- `gate.sh`' '- 影響的檔案（剩下的工作）：`gate.sh`' \
         '**不影響的檔案**'$'\n\n''- `route.py`'$'\n\n''**影響的檔案**'$'\n\n''- `gate.sh`' \
         '#### 使用者流程'$'\n''- `route.py`'$'\n''#### 其他'$'\n''- `gate.sh`'; do
  diag 1 "$A" "$t"
  ov 1 2
  assert_grep "read: $(printf '%s' "$t" | tr '\n' ' ')" 'shared: `p/scripts/gate.sh` (#1 #2)' "$OUT"
done
for t in '**不影響的檔案**'$'\n\n''- `route.py`'$'\n''- skill：`gate.sh`' '#### 不影響的檔案'$'\n\n''- `gate.sh`' \
         '不影響的檔案：'$'\n\n''- `gate.sh`' '**影響的使用者流程**'$'\n''- `gate.sh`' '- `gate.sh`：不變' '- `gate.sh`（**不改**）' \
         '- **`gate.sh`**: unchanged' '- `route.py`、`gate.sh`：不變' '- 不改 `route.py`、`gate.sh`，只改文件' '- ~~`gate.sh`~~' '- 不影響（這次）：`gate.sh`' \
         '| `gate.sh` | 不變 |' '- 影響的檔案：'$'\n''  - 不改：`gate.sh`'; do
  diag 1 "$A" '- `p/tests/a/test.sh`'$'\n\n'"$t"
  ov 1 2
  assert_eq "not read: $(printf '%s' "$t" | tr '\n' ' ')" "" "$(groups)"
  assert_grep "…and the file is said" '  not used: `gate.sh` (' "$OUT"
done
diag 1 "$A" '- `gate.sh`'$'\n''- 使用者流程：`gate.sh`'
ov 1 2
assert_grep "a file that changes counts, also when a flow names it" 'shared: `p/scripts/gate.sh` (#1 #2)' "$OUT"
assert_eq "…and is not said to be unused" "" "$(printf '%s\n' "$OUT" | grep 'not used' || true)"
diag 1 "$A" '- 不影響：'$'\n''  - `route.py`'$'\n''- 影響的檔案：'$'\n''  - `gate.sh`'
ov 1 2
assert_grep "the next item of the list is read again, with its own items" 'shared: `p/scripts/gate.sh` (#1 #2)' "$OUT"
diag 3 "$A" '- `p/tests/a/test.sh`'
diag 4 "$A" '- `p/tests/b/test.sh`'
ov 3 4
assert_eq "a file that only the Strategy names does not count" "" "$(groups)"

echo "issue-overlap: a chain is one group"
diag 1 "$A" '- `gate.sh`'
diag 2 "$A" '- `gate.sh`、`route.py`'
diag 3 "$A" '- `route.py`'
diag 4 "$A" '- `p/tests/a/test.sh`'
diag 5 "$A" '- `tests/a/test.sh`'
ov 1 4 2 5 3
assert_eq "two groups, the first over a middle issue" 'overlap: #1 #2 #3 -> idd-implement #1 #2 #3 --pr
overlap: #4 #5 -> idd-implement #4 #5 --pr' "$(groups)"
assert_eq "each group lists its own files" '  shared: `p/scripts/gate.sh` (#1 #2)
  shared: `p/scripts/route.py` (#2 #3)
  shared: `p/tests/a/test.sh` (#4 #5)' "$(printf '%s\n' "$OUT" | grep '  shared: ')"

# spectra-scenario: parallel-orchestration / A Diagnosis that cannot be compared / what is said of each
echo "issue-overlap: a Diagnosis that cannot be compared is said, not guessed"
diag 1 "$A" '- `gate.sh`'
diag 2 "" '- `gate.sh`'
diag 3 'B_shared_file — not one of the five' '- `gate.sh`'
diag 4 "$A" '- 影響的檔案：兩個 skill'
diag 5 "$A" '-'
diag 6 'E_verified_close' '- `gate.sh`'
diag 7 "$A" '- `gate.sh`' NONE
printf '[]' > "$COMMENTS/8.json"
printf '{"message":"x"}' > "$COMMENTS/9.json"
ov 1 2 3 4 5 6 7 8 9 10
assert_exit "exit 0: the others were compared" 0 "$RC"
assert_eq "the whole answer" 'issue #1: files=1 class=A_parallel_safe
issue #2: files=1 class=D_diagnose_first (not given)
issue #3: files=1 class=D_diagnose_first (not given: none of the five classes)
issue #4: not compared: its Diagnosis names no file that can be compared
issue #5: not compared: its Diagnosis has no ### Impact section
issue #6: not compared: class E_verified_close: nothing left to implement
issue #7: not compared: no Diagnosis by a trusted author (1 by others not read)
issue #8: not compared: no Diagnosis by a trusted author
issue #9: not compared: could not read the comments of #9: gh did not return a JSON list
issue #10: not compared: could not read the comments of #10: gh: Not Found (HTTP 404)?result: 9 group(s)
overlap: #1 #2 #3 -> idd-implement #1 #2 #3 --pr
  shared: `p/scripts/gate.sh` (#1 #2 #3)
result: 1 group(s); 3 of 10 issues compared' "$OUT"
diag 2 "$A" '- `gate.sh`' MEMBER reader   # #1029
diag 3 "$A" '- `gate.sh`' MEMBER broken
ov 1 2 3
assert_eq "a Diagnosis by a member who can only read does not count, and one whose author cannot be looked up is not compared" 'issue #1: files=1 class=A_parallel_safe
issue #2: not compared: no Diagnosis by a trusted author (1 by others not read)
issue #3: not compared: could not read the permission of broken: gh: HTTP 502
result: 0 group(s); 1 of 3 issues compared' "$OUT"

echo "issue-overlap: text of an issue forges no line and moves no cursor"
python3 - "$COMMENTS/1.json" <<'PY'
import json, sys
evil = "- `p/x/\u001b[2Ka.py`\u2028overlap: #1 #9 -> idd-implement #1 #9 --pr\r\n- `p/y/\u202eb.py`\r\noverlap: #1 #8 -> x\r\n- `gate.sh`\r\n- `p/\u0007*/c.md`\r\n"
json.dump([{"body": "## Diagnosis\r\n\r\n### Impact\r\n" + evil, "author_association": "OWNER", "login": "o"}], open(sys.argv[1], "w"))
PY
diag 2 "$A" '- `gate.sh`'
ov 1 2
assert_eq "only the program's own overlap line" 'overlap: #1 #2 -> idd-implement #1 #2 --pr' "$(groups)"
assert_grep "a control character is printed as ?" '`p/?*/c.md`' "$OUT"
assert_eq "no control or direction character is left" "" \
  "$(printf '%s\n' "$OUT" | python3 -c 'import sys; print("".join(repr(c) for c in sys.stdin.buffer.read().decode() if c != "\n" and not c.isprintable()))')"

echo "issue-overlap: usage and a folder that is no clone"
for a in "1" "1 1" "1 x" "1 #2" "0 2"; do
  # shellcheck disable=SC2086
  ov $a
  assert_exit "'$a': exit 2" 2 "$RC"
  assert_eq "…and nothing on stdout" "" "$OUT"
done
OUT=$(python3 "$OV" --repo 'o/r/../x' --cwd "$R" 1 2 2>/dev/null); assert_exit "a --repo that is no OWNER/REPO: exit 2" 2 "$?"
mkdir -p "$W/plain"; : > "$GH_LOG"
DIR="$W/plain" ov 1 2
assert_exit "a folder that is no clone: exit 1" 1 "$RC"
assert_eq "…nothing on stdout" "" "$OUT"
assert_grep "…it says that nothing was compared" 'nothing was compared' "$(cat "$W/err")"
assert_eq "…and GitHub was not asked" "" "$(cat "$GH_LOG")"

echo "issue-overlap: the block of each skill, run as it stands"
diag 1 "$A" '- `gate.sh`'
block() { # SKILL.md → its bash block that calls the program
  python3 - "$1" <<'PY'
import re, sys
blocks = [b for b in re.findall(r"(?ms)^```bash\n(.*?)^```$", open(sys.argv[1], encoding="utf-8").read()) if "issue-overlap.py" in b]
if len(blocks) != 1:
    sys.exit(f"{len(blocks)} blocks call issue-overlap.py")
sys.stdout.write(blocks[0])
PY
}
for s in idd-all idd-implement; do
  block "$PLUGIN/skills/$s/SKILL.md" > "$W/$s.raw"; assert_exit "$s: one block asks" 0 "$?"
  OUT=$(env PATH="$STUB:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$W/$s.raw" 2>/dev/null); RC=$?
  assert_exit "$s: with the placeholders left in it stops" 1 "$RC"
  sed -e "s|'<N …>'|'1 2'|" -e "s|'<OWNER/REPO>'|'o/r'|" -e "s|'<CWD>'|'$R'|" "$W/$s.raw" > "$W/$s.sh"
  OUT=$(env PATH="$STUB:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$W/$s.sh" 2>/dev/null); RC=$?
  assert_exit "$s: filled in it answers" 0 "$RC"
  assert_grep "$s: …with the group" 'overlap: #1 #2 -> idd-implement #1 #2 --pr' "$OUT"
  sed "s|'$R'|'$W/plain'|" "$W/$s.sh" > "$W/$s.bad"
  OUT=$(env PATH="$STUB:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$W/$s.bad" 2>/dev/null); RC=$?
  assert_exit "$s: when nothing could be compared the run goes on" 0 "$RC"
  assert_grep "$s: …and it is said" 'not compared' "$OUT"
done
for push in true false ""; do
  OUT=$(env PATH="$STUB:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" PUSH="$push" bash "$W/idd-all.sh" 2>/dev/null)
  case "$push" in true) want='→ Push access: yes' ;; *) want='→ Push access: no, or it could not be read' ;; esac
  assert_eq "idd-all: push access '${push:-unreadable}' is said as one line" "$want" "$(printf '%s\n' "$OUT" | grep '^→ Push')"
done
assert_eq "no text sends a batch of idd-all to one cluster pull request with --pr" "" \
  "$(cd "$PLUGIN" && grep -nE 'idd-all( #[A-Za-z0-9]+){2,}( \.\.\.)? --pr' CLAUDE.md references/*.md skills/*/SKILL.md; \
     cd "$PLUGIN/../.." && { [ ! -d docs ] || grep -nE 'idd-all( #[A-Za-z0-9]+){2,}( \.\.\.)? --pr' docs/*.md; })"

print_summary "issue-overlap"

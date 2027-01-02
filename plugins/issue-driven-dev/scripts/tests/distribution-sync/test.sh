#!/usr/bin/env bash
# Test: scripts/distribution-sync.py — the mechanical half of idd-close Step 6.5 (#781).
#
#   A  the script and the bash it took the place of (before-781/) give the same type, plugin, candidates and comment for
#      the same repository, and each case has the expected answer written out here too
#   B  the audit of each choice, beside the old bash
#   C  record: what it does when the comment cannot be read, or the wrapper refuses
#   D  the commands as they stand in the skill: with a placeholder left in they stop, filled in they run
#   E  which texts --choice and --note take: a table, each text beside the old bash, in the commands of the skill
#
# gh and gh-egress.sh are stand-ins; the real wrapper behind record is run by the suites marketplace-members and
# close-cloud, which also hold the texts of more repositories. No network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
unset CLAUDE_PLUGIN_ROOT IDD_GH_BIN GH_REPO CWD NUMBER GITHUB_REPO IDD_DISTRIBUTION_SYNC_PROMPT CLAUDE_CODE_REMOTE
SKILL="$PLUGIN/skills/idd-close/SKILL.md"
REF="$PLUGIN/references/distribution-detection.md"

# ── stand-ins ───────────────────────────────────────────────────────────────
mkdir -p "$W/bin" "$W/scratch" "$W/egress"
cat > "$W/bin/gh" <<'GH'
#!/bin/sh
# the closing comment 77 of acme/tool, and nothing else
echo "$*" >> "$GH_LOG"
[ "$*" = "api /repos/acme/tool/issues/comments/77 -q .body" ] || exit 1
[ "${GH_FAILS:-0}" = 0 ] || exit 1
printf '## Closing Summary\n\n### Problem\n\nIt crashed: `$(echo x)` 100%% "q" — 修好了\n\n\n'
GH
plugin_root() { # name → a plugin root with every script of the plugin and a stand-in for gh-egress.sh
  local r="$W/$1" f; mkdir -p "$r/scripts"
  for f in "$PLUGIN"/scripts/*; do case "${f##*/}" in gh-egress.sh|tests) ;; *) ln -s "$f" "$r/scripts/${f##*/}" ;; esac; done
  cat > "$r/scripts/gh-egress.sh" <<'E'
#!/usr/bin/env bash
# keeps its arguments, and the body file under a fixed name; exits with EGRESS_RC
n=0; printf 'call\n' >> "$EGRESS/calls"; : > "$EGRESS/args"
while [ $# -gt 0 ]; do
  if [ "$1" = --body-file ]; then cp "$2" "$EGRESS/body"; printf '%s\n' "$2" > "$EGRESS/path"; printf -- '--body-file\nFILE\n' >> "$EGRESS/args"; shift
  else printf '%s\n' "$1" >> "$EGRESS/args"; fi
  shift
done
echo "the wrapper's own word"
exit "${EGRESS_RC:-0}"
E
  chmod +x "$r/scripts/gh-egress.sh"
}
/bin/chmod +x "$W/bin/gh"
export GH_LOG="$W/gh.log" EGRESS="$W/egress"; : > "$GH_LOG"
plugin_root root
plugin_root no-scan; rm "$W/no-scan/scripts/marketplace-members.py"
plugin_root no-change; rm "$W/no-change/scripts/no-repo-change.py"; printf 'import sys\nsys.exit(0)\n' > "$W/no-change/scripts/no-repo-change.py"
plugin_root nameless; rm "$W/nameless/scripts/marketplace-members.py"
printf 'print("verdict\\tmember\\ncandidate\\t\\ncandidate\\tsecond")\n' > "$W/nameless/scripts/marketplace-members.py"

# ── repositories ────────────────────────────────────────────────────────────
manifest() { mkdir -p "$1/.claude-plugin"; printf '{"name":"m","plugins":%s}\n' "$2" > "$1/.claude-plugin/marketplace.json"; }
repo() { git_fixture_init "$1" -b main; git -C "$1" commit -q --allow-empty -m init; git -C "$1" remote add origin "https://github.com/acme/tool.git"; }
wrapper() { mkdir -p "$1/bin"; printf '#!/bin/sh\n%s\n' "${3:-gh release download v1 --repo acme/tool}" > "$1/bin/$2"; }
commit() { # directory, message, file … — a commit that changes these files
  local d="$1" m="$2" f; shift 2
  for f in "$@"; do mkdir -p "$d/$(dirname "$f")"; echo x >> "$d/$f"; done
  git -C "$d" add -A; git -C "$d" commit -q -m "$m"
}
R="$W/r"; M="$W/market"; mkdir -p "$R" "$M"
for d in plain empty-bin sh-mcp sh-cli bare-cli bare-mcp named-only binary nested many; do repo "$R/$d"; done
mkdir -p "$R/empty-bin/bin" "$R/nested/bin/lib" "$R/sh-cli/src/deep"
wrapper "$R/sh-mcp" some-mcp-wrapper.sh
wrapper "$R/sh-cli" install.sh 'curl -L https://github.com/acme/tool/releases/latest/download/tool'
wrapper "$R/bare-cli" che-keychain 'API_URL="https://api.github.com/repos/acme/tool/releases/tags/v1"'
wrapper "$R/bare-mcp" che-transport-mcp 'asset_url="https://github.com/${GITHUB_REPO}/releases/download/v1/tool"'
wrapper "$R/named-only" not-a-wrapper-mcp.sh 'echo mcp'
printf 'gh release download v1\n' > "$R/nested/bin/lib/fetch"; printf 'gh release download v1\n' > "$R/nested/bin/.hidden"
mkdir -p "$R/binary/bin"; printf '\177ELF\002\001\000gh release download v1\000\n' > "$R/binary/bin/tool"
mkdir -p "$W/no-git"; wrapper "$W/no-git" fetch
wrapper "$R/many" zz-last   # behind 500 long names: more than one command takes when the stack is small (128 KB, Linux)
python3 -I -c 'import sys
for i in range(500): open("%s/%03d-%s" % (sys.argv[1], i, "n" * 240), "w").close()' "$R/many/bin"
NPM='{"name":"pkg","source":{"source":"npm","package":"@acme/pkg"}}'; SELF='{"name":"tool","source":{"source":"github","repo":"acme/tool"}}'
for d in plugin plugin-mcp plugin-cli npm; do mkdir -p "$M/$d"; repo "$M/$d/tool"; done
manifest "$M/plugin" "[$SELF,$NPM]"; manifest "$M/plugin-mcp" "[$SELF]"; manifest "$M/plugin-cli" "[$SELF]"; manifest "$M/npm" "[$NPM]"
wrapper "$M/plugin-mcp/tool" tool-mcp; wrapper "$M/plugin-cli/tool" tool
H="$W/host"; repo "$H"
manifest "$H" '[{"name":"alpha","source":"./plugins/alpha"},{"name":"beta","source":"./plugins/beta"}]'
commit "$H" "chore: two plugins" plugins/alpha/a.md plugins/beta/b.md
commit "$H" "feat: a flag (#31)" cli/main.swift
commit "$H" "feat: alpha (#42)" plugins/alpha/a.md
commit "$H" "feat: both plugins (#43)" plugins/alpha/a.md plugins/beta/b.md

# ── the two ways to run the step ────────────────────────────────────────────
stamped() { LC_ALL=C sed 's/^- \*\*At\*\*: [0-9]\{4\}-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z$/- **At**: TIME/'; }
sent() { # what reached the wrapper: its arguments on one line, then the body; or nothing
  [ ! -e "$W/egress/args" ] || { tr '\n' ' ' < "$W/egress/args"; echo; stamped < "$W/egress/body"; }; }
clean() { rm -f "$W/egress/args" "$W/egress/body" "$W/egress/calls" "$W/egress/path"; : > "$GH_LOG"; }
field() { python3 -I -c 'import json,sys
v = json.load(open(sys.argv[1], encoding="utf-8"))[sys.argv[2]]
print("\n".join(v.values() if isinstance(v, dict) else v) if isinstance(v, (list, dict)) else json.dumps(v) if isinstance(v, bool) else v)' "$W/out.json" "$1"; }

# before <directory> <issue> [VAR=value …] → OUT (type, plugin, candidates), SENT. ROOT_NAME: the plugin root.
before() {
  local dir="$1" n="$2"; shift 2; clean
  { tail -n +5 "$HERE/before-781/detection.sh"
    printf '%s\n' 'printf "%s|%s|%s" "$DISTRIBUTION_TYPE" "$PLUGIN_NAME" "$(printf "%s" "$PLUGIN_CANDIDATES" | tr "\n" ",")" > "$ANSWER"'
    [ -z "${USER_CHOICE:-}" ] || cat "$HERE/before-781/after-the-question.sh"; } > "$W/before.sh"
  (cd "$dir" && { [ -z "${GONE:-}" ] || rmdir "$dir"; } && env HOME="$W" PATH="$W/bin:$PATH" TMPDIR="$W/scratch" CLAUDE_PLUGIN_ROOT="$W/${ROOT_NAME:-root}" ANSWER="$W/answer" \
     USER_CHOICE="${USER_CHOICE:-}" NUMBER="$n" GITHUB_REPO=acme/tool SCRUB_LEVEL=warn CLOSING_COMMENT_ID=77 "$@" bash "$W/before.sh") > "$W/before.out" 2> "$W/before.err"
  OUT="$(cat "$W/answer")"; SENT="$(sent)"; [ -z "${GONE:-}" ] || mkdir "$dir"
}
sync() { # <directory> [VAR=value …] -- <arguments>: the script → RC, $W/out.json, $W/err
  local dir="$1" vars; shift; vars=()
  while [ "$1" != -- ]; do vars+=("$1"); shift; done; shift
  (cd "$dir" && { [ -z "${GONE:-}" ] || rmdir "$dir"; } && { [ -z "${STACK:-}" ] || ulimit -s "$STACK"; } \
     && env HOME="$W" PATH="$W/bin:$PATH" TMPDIR="$W/scratch" ${vars[@]+"${vars[@]}"} \
     python3 -I "$W/${ROOT_NAME:-root}/scripts/distribution-sync.py" "$@") > "$W/out.json" 2> "$W/err"; RC=$?
  [ -z "${GONE:-}" ] || mkdir "$dir"
}
record() { sync "$IN" "${VARS[@]}" -- record --repo acme/tool --comment-id 77 --detected "$SAVED" --scrub-attested warn "$@"; }
VARS=(A=1)
# after <directory> <issue> [VAR=value …] → the same two, from the script; ASK, SAVED. IN: the folder, where record runs too
after() {
  local dir="$1" n="$2" cwd="$1" in_repo=acme/tool v; shift 2; clean; IN="$dir"
  for v in "$@"; do case "$v" in CWD=*) cwd="${v#CWD=}" ;; GITHUB_REPO=*) in_repo="${v#GITHUB_REPO=}" ;; esac; done
  sync "$dir" ${1+"$@"} -- detect --cwd="$cwd" --issue="$n" --github-repo="$in_repo"
  [ "$RC" = 0 ] || { OUT="exit $RC: $(cat "$W/err")"; SENT=""; ASK=""; SAVED=""; return; }
  OUT="$(field type)|$(field plugin)|$(field candidates | paste -sd, -)"; ASK="$(field ask)"; SAVED="$(field saved)"
  if [ "$ASK" = false ]; then record; elif [ -n "${CHOICE:-}" ]; then record --choice "$CHOICE"; fi
  SENT="$(sent)"
}
# same <what> <type|plugin|candidates> <text the comment gets, or "asked"> <directory> <issue> [VAR=value …]
same() {
  local what="$1" want="$2" text="$3" old oldsent; shift 3
  before "$@"; old="$OUT"; oldsent="$SENT"
  after "$@"
  assert_eq "$what: the answer" "$want" "$OUT"
  assert_eq "$what: … is the one of the old bash" "$old" "$OUT"
  if [ "$text" = asked ]; then
    assert_eq "$what: … somebody is asked, nothing is written yet" "true||" "$ASK|$SENT|$oldsent"
  else
    assert_grep "$what: … the comment says why" "- **Detected**: $text" "$SENT"
    assert_eq "$what: … the same arguments and the same comment as the old bash sent" "$oldsent" "$SENT"
  fi
}

echo "A. the same answer as the bash that stood in the skill"
# spectra-scenario: distribution-detection / a close in a repository that is not distributed / the script answers as the block did
NOT='not a distribution repo (skipped)'
same "no marketplace, no bin/" "n/a||" "$NOT" "$R/plain" 7
same "an empty bin/" "n/a||" "$NOT" "$R/empty-bin" 7
same "an MCP wrapper" "mcp||" asked "$R/sh-mcp" 7
same "a CLI wrapper, from a folder below the root" "cli||" asked "$R/sh-cli/src/deep" 7
same "a wrapper without an extension" "cli||" asked "$R/bare-cli" 7
same "an MCP wrapper without an extension" "mcp||" asked "$R/bare-mcp" 7
same "a file named mcp without a release address" "n/a||" "$NOT" "$R/named-only" 7
same "a compiled binary with a release address in it" "n/a||" "$NOT" "$R/binary" 7
same "the address only in a folder of bin/ and in a hidden file" "n/a||" "$NOT" "$R/nested" 7
same "a folder that is no git repository" "cli||" asked "$W/no-git" 7
same "a plugin" "plugin|tool|tool" asked "$M/plugin/tool" 7
same "a plugin with an MCP wrapper" "plugin+mcp|tool|tool" asked "$M/plugin-mcp/tool" 7
same "a plugin with a CLI wrapper" "plugin+cli|tool|tool" asked "$M/plugin-cli/tool" 7
same "an entry that is not judged" "n/a||" "not determined: 1 marketplace entry could not be judged (skipped)" "$M/npm/tool" 7
same "a host, no plugin touched" "n/a||" "no plugin touched (skipped)" "$H" 31
same "a host, one plugin touched" "plugin|alpha|alpha" asked "$H" 42
same "a host, both plugins touched" "plugin|alpha|alpha,beta" asked "$H" 43
same "a host, no commit names the issue" "plugin|alpha|alpha,beta" asked "$H" 7
same "a host, CWD in the second plugin" "plugin|beta|beta,alpha" asked "$H" 7 CWD="$H/plugins/beta"
same "the command runs in one repository, CWD names another: the first is judged" "cli||" asked "$R/sh-cli" 7 CWD="$H/plugins/beta"
ROOT_NAME=no-change; same "the issue left no change" "n/a||alpha,beta" "no change in the repository (skipped)" "$H" 7
ROOT_NAME=no-scan; same "the scan did not run" "n/a||" "not determined: the marketplace check gave no answer (skipped)" "$M/plugin/tool" 7
same "the scan did not run, and there is a wrapper" "mcp||" asked "$M/plugin-mcp/tool" 7
ROOT_NAME=nameless; same "a candidate without a name" "n/a||,second" "not determined: a marketplace lists this repository but the plugin name could not be read (skipped)" "$R/plain" 7
assert_grep "… and a warning says so" "WARN: distribution type=plugin but plugin name unresolvable" "$(cat "$W/before.err")"
ROOT_NAME=root
mkdir "$W/gone"; GONE=1
same "the folder of the close was deleted, and --cwd names it" "n/a||" "not determined: the marketplace check gave no answer (skipped)" "$W/gone" 7
same "… and --cwd names another one" "n/a||" "not determined: the marketplace check gave no answer (skipped)" "$W/gone" 7 CWD="$W"; GONE=""
# what the old bash took, the script takes: a value that is not a placeholder does not stop it
same "CWD is a folder that is not there" "plugin|alpha|alpha,beta" asked "$H" 7 CWD="$W/gone/plugins/beta"
same "CWD is relative" "plugin|beta|beta,alpha" asked "$H" 7 CWD=plugins/beta
same "CWD is empty: the folder the command runs in" "plugin|beta|beta,alpha" asked "$H/plugins/beta" 7 CWD=
for n in '#42' 042 ''; do same "an issue that is no number: '$n'" "plugin|alpha|alpha,beta" asked "$H" "$n"; done
for v in acme github.com/acme/tool ''; do same "a repository that is not OWNER/REPO: '$v'" "plugin|alpha|alpha" asked "$H" 42 GITHUB_REPO="$v"; done
# the scan itself takes such a value for an option and gives no answer, as it did for the old bash
same "CWD begins with -" "n/a||" "not determined: the marketplace check gave no answer (skipped)" "$H" 7 CWD=-x
for v in CWD GITHUB_REPO; do same "$v begins with -, and there is a wrapper" "cli||" asked "$R/sh-cli" 7 "$v=-x"; done
same "an issue that begins with -, and there is a wrapper" "cli||" asked "$R/sh-cli" -x
STACK=512; same "a bin/ with more file names than one command takes" "cli||" asked "$R/many" 7; STACK=""
for d in "$M/plugin/tool" "$M/plugin-mcp/tool" "$R/sh-cli"; do
  same "${d#"$W"/}, the prompt is switched off" "$(before "$d" 7; printf %s "$OUT")" "$(before "$d" 7; printf %s "${OUT%%|*}")" "$d" 7 IDD_DISTRIBUTION_SYNC_PROMPT=false
done
assert_grep "… the comment says who switched it off" "- **Choice**: prompt skipped (IDD_DISTRIBUTION_SYNC_PROMPT=false, per IC_R011-style rollback)" "$SENT"
sync "$W" A=1 -- detect --repo-root "$R/sh-mcp" --cwd "$H" --issue 7
assert_eq "--repo-root names another repository than the one the command runs in, and no --github-repo" "0|mcp|mcp" "$RC|$(field type)|$(field detected)"
same "no distribution: the switch changes nothing" "n/a||" "$NOT" "$R/plain" 7 IDD_DISTRIBUTION_SYNC_PROMPT=false

echo "B. after the question"
# spectra-scenario: distribution-detection / the person answers the question / the audit of each choice
CHAINS=(
  "$M/plugin/tool|/harness-devtools:plugin-update tool"
  "$R/sh-mcp|/harness-devtools:mcp-deploy"
  "$R/sh-cli|/harness-devtools:cli-deploy"
  "$M/plugin-mcp/tool|/harness-devtools:mcp-deploy → /harness-devtools:plugin-update tool"
  "$M/plugin-cli/tool|/harness-devtools:cli-deploy → /harness-devtools:plugin-update tool"
)
own_words() { # <directory> <answer>: the person's own words, which AskUserQuestion always allows
  USER_CHOICE="$2" before "$1" 7; old="$SENT"; CHOICE="$2" after "$1" 7
  assert_grep "$name, own words: the comment holds them as they are" "- **Choice**: $2" "$SENT"
  assert_eq "$name, own words: the same comment as the old bash sent ($2)" "$old" "$SENT"
}
for row in "${CHAINS[@]}"; do
  d="${row%%|*}"; chain="${row#*|}"; name="${d#"$W"/}"
  for c in "chain|chain to $chain now" "skip|skip — I'll sync manually later" "not-applicable|not applicable — this issue doesn't ship"; do
    USER_CHOICE="${c#*|}" before "$d" 7; old="$SENT"
    CHOICE="${c%%|*}" after "$d" 7
    assert_grep "$name, ${c%%|*}: the comment holds the label" "- **Choice**: ${c#*|}" "$SENT"
    assert_eq "$name, ${c%%|*}: the same comment as the old bash sent" "$old" "$SENT"
  done
  # the last three begin like a label, and get its outcome
  for c in "only the binary, not the plugin" "skip until #12 is in, it's \`soon\`" "not applicable here" "chain to the first only"; do own_words "$d" "$c"; done
  after "$d" 7; kind="$(field type)"
  assert_eq "$name: the labels to offer, and the skills in their order" \
    "chain to $chain now|skip — I'll sync manually later|not applicable — this issue doesn't ship|$chain" "$(field options | paste -sd'|' -)|$(field chain | awk 'NR>1{printf " → "}{printf "%s",$0}')"
  record --choice held; SENT="$(sent)"
  assert_eq "$name, held: remote CI is not green, and no line names a choice or an outcome" "- **Detected**: $kind; held, remote CI not green 0" \
    "$(grep '^- \*\*Detected' <<< "$SENT") $(grep -cE '^- \*\*(Choice|Outcome)' <<< "$SENT")"
done
after "$M/plugin/tool" 7; record --choice held
assert_eq "remote CI is not green: held, with the note of the scan" "## Closing Summary

### Problem

It crashed: \`\$(echo x)\` 100% \"q\" — 修好了

### Distribution Sync

- **Detected**: plugin; held, remote CI not green
- **Marketplace entries not judged**: pkg (source type npm names no repository to compare)
- **At**: TIME" "$(sent | tail -n +2)"
after "$H" 7; record --choice skip --candidate 2 --note "**Candidates**: 2, the second was picked"
assert_grep "another candidate: the command names it" '- **Outcome**: pending — run `/harness-devtools:plugin-update beta` when ready' "$(sent)"
assert_eq "… and the caller's own line stands before the time" '- **Candidates**: 2, the second was picked|- **At**: TIME|' "$(sent | tail -2 | tr '\n' '|')"
assert_eq "the answer that was recorded is removed, and so is the text that was sent" "gone " "$([ -e "$SAVED" ] || echo gone) $(ls "$W/scratch" | grep idd-close-patch)"

echo "C. record: what does not go through is said, and the close goes on"
# spectra-scenario: distribution-detection / the closing comment cannot be changed / a lost audit does not stop the close
said() { sed "s#$W/scratch/idd-close-patch-[A-Za-z0-9_]*#KEPT#g" "$1"; }   # stderr, the name of the kept file aside
after "$R/sh-cli" 7; : > "$GH_LOG"
sync "$W" A=1 -- record --repo acme/tool --detected "$SAVED" --choice skip --scrub-attested warn
assert_eq "no --comment-id: exit 0, nothing read, nothing sent" "0|0|" "$RC|$(grep -c . "$GH_LOG")|$(sent)"
assert_grep "… and a warning" "WARN: no closing comment was named" "$(cat "$W/err")"
export GH_FAILS=1; before "$R/plain" 7; old="$(said "$W/before.err")"; after "$R/plain" 7; unset GH_FAILS
assert_eq "the comment cannot be read: exit 0, nothing sent" "0|" "$RC|$SENT"
assert_eq "… with the warning of the old bash" "WARN: gh api fetch failed for comment 77 — audit trail PATCH skipped|$old" "$(said "$W/err")|$(said "$W/err")"
for code in 1 10 11 16 17; do
  export EGRESS_RC=$code
  rm -f "$W/scratch"/idd-close-patch-*; before "$R/plain" 7; old="$(said "$W/before.err")"; oldkept="$(ls "$W/scratch" | grep -c idd-close-patch)"
  rm -f "$W/scratch"/idd-close-patch-*; after "$R/plain" 7; unset EGRESS_RC
  assert_eq "the wrapper ends with $code: exit 0, and the words of the old bash" "0|$old" "$RC|$(said "$W/err")"
  assert_grep "… which name the code" "WARN: the closing comment was not updated (gh-egress exit $code) — audit trail incomplete" "$(cat "$W/err")"
  assert_eq "… and the text is kept when the old bash kept it" "$oldkept" "$(ls "$W/scratch" | grep -c idd-close-patch)"
done
KEPT="$(ls "$W/scratch"/idd-close-patch-* 2>/dev/null)"
assert_eq "a text that has to be shown first is kept whole" "$(cat "$W/egress/body"; echo .)" "$(cat "$KEPT"; echo .)"
VARS=(EGRESS_RC=17); after "$R/sh-cli" 7; record --choice skip --mention-attested alice,bob; VARS=(A=1)
assert_eq "the names that were confirmed in Step 4 go along" "edit-comment 77 --repo acme/tool --body-file FILE --scrub-attested warn --mention-attested alice,bob " "$(sent | head -1)"
assert_grep "… and into the command for after the person agreed" "--shown THAT_VALUE --scrub-attested warn --mention-attested 'alice,bob'" "$(cat "$W/err")"
mkdir "$W/it's"; VARS=(EGRESS_RC=17 TMPDIR="$W/it's"); after "$R/sh-cli" 7; record --choice skip --mention-attested "al'ice; echo x"; VARS=(A=1)
printf 'printf "%%s\\n" %s\n' "$(sed -n 's/^.*send exactly that file: gh-egress.sh //p' "$W/err")" > "$W/printed.sh"
assert_eq "… where a quote in a value ends nothing: the shell reads the same values" "edit-comment 77 --repo acme/tool --body-file $(cat "$W/egress/path") --shown THAT_VALUE --scrub-attested warn --mention-attested al'ice; echo x" "$(bash "$W/printed.sh" | paste -sd' ' -)"
refused() { # what, expected word on stderr, arguments of record
  local what="$1" word="$2"; shift 2; clean; sync "$W" A=1 -- record --repo acme/tool --comment-id 77 --scrub-attested warn "$@"
  assert_eq "$what: exit 2, nothing read, nothing sent" "2|0|" "$RC|$(grep -c . "$GH_LOG")|$(sent)"; assert_grep "… and says why" "$word" "$(cat "$W/err")"; }
after "$R/sh-cli" 7
refused "a question that was not answered" "--choice" --detected "$SAVED"
refused "a candidate of a repository that has none" "--candidate" --detected "$SAVED" --choice skip --candidate 1
after "$H" 7
refused "a candidate that is not in the list" "--candidate" --detected "$SAVED" --choice skip --candidate 3
refused "a candidate before the first" "--candidate" --detected "$SAVED" --choice skip --candidate 0
refused "a comment named by its address" "--comment-id" --detected "$SAVED" --choice skip --comment-id "https://github.com/acme/tool/issues/7#issuecomment-77"
refused "a repository that is not OWNER/REPO" "--repo" --detected "$SAVED" --choice skip --repo github.com/acme/tool
refused "a privacy level that does not exist" "--scrub-attested" --detected "$SAVED" --choice skip --scrub-attested third-party
for v in "--note|<one line>" "--mention-attested|<names>" "--mention-attested|alice,<login>" "--choice|<the words>" \
         "--repo|<OWNER/REPO>" "--comment-id|<COMMENT_ID>" "--detected|<FILE>" "--scrub-attested|<SCRUB>"; do
  refused "a placeholder left in ${v%%|*}: ${v#*|}" "${v%%|*} was not filled in" --detected "$SAVED" --choice skip "${v%%|*}" "${v#*|}"
done
sync "$R/plain" A=1 -- detect --cwd "$R/plain" --issue 7 --github-repo acme/tool; SAVED="$(field saved)"
refused "a choice where nothing was asked" "--choice" --detected "$SAVED" --choice skip
for v in '{"type": 3}' '[]' 'x' '{"type":"plugin","detected":"plugin","candidates":[],"notes":[],"ask":true}' \
         '{"type":"app","detected":"app","candidates":["a"],"notes":[],"ask":true}' '{"type":"cli","detected":"cli","candidates":[],"notes":["\ud800"],"ask":true}' \
         '{"detected":"x","candidates":[],"notes":[],"ask":false}' '{"type":"app","detected":"x","candidates":[],"notes":[],"ask":false}' \
         '{"type":"n/a","detected":"x","candidates":[],"notes":[],"ask":true}' '{"type":"cli","detected":"cli","candidates":[],"notes":"abc","ask":true}' \
         '{"type":"cli","detected":"cli","candidates":[],"notes":{},"ask":true}' '{"type":"plugin","detected":"plugin","candidates":{"a":1},"notes":[],"ask":true}' \
         '{"type":"plugin","detected":"plugin","candidates":"abc","notes":[],"ask":true}' '{"type":"cli","detected":"cli","candidates":[],"notes":["a\n\n## Closing Summary"],"ask":true}' \
         '{"type":"n/a","detected":"x\r## Closing Summary","candidates":[],"notes":[],"ask":false}' "$(printf '%0200000d' 0 | tr 0 '[')"; do
  printf '%s\n' "$v" > "$W/other.json"; c=(--choice skip); case "$v" in *'"ask":false'*) c=() ;; esac
  refused "a file that detect did not write: ${v:0:130}" "--detected" --detected "$W/other.json" ${c[@]+"${c[@]}"}
done
refused "a file that is not there" "--detected" --detected "$W/none.json" --choice skip

echo "D. the commands in the skill"
# spectra-scenario: distribution-detection / a command of the skill is run as it is written / placeholders stop the two commands
cut_command() { # <subcommand> → the fenced bash block of the skill that runs it
  python3 -I - "$SKILL" "distribution-sync.py\" $1" <<'PY'
import re, sys
hits = [b for b in re.findall(r"^```bash\n(.*?)^```", open(sys.argv[1], encoding="utf-8").read(), re.S | re.M) if sys.argv[2] in b]
print(hits[0] if len(hits) == 1 else "echo %d blocks\n" % len(hits), end="")
PY
}
for sub in detect record; do
  cut_command "$sub" > "$W/$sub.sh"
  assert_eq "$sub: the block is one command, so that a rule can name it (#341)" "1|python3 -I \"\${CLAUDE_PLUGIN_ROOT}/scripts/distribution-sync.py\" $sub" \
    "$(grep -c . "$W/$sub.sh")|$(sed "s/\(distribution-sync.py\" $sub\).*/\1/" "$W/$sub.sh")"
done
run_block() { # <shell> <file> → RC, $W/out.json, $W/err; a new shell in the host, as the Bash tool runs it
  local f=""; case "$1" in */zsh|zsh) f=-f ;; esac
  (cd "$H" && env HOME="$W" PATH="$W/bin:$PATH" TMPDIR="$W/scratch" CLAUDE_PLUGIN_ROOT="$W/root" "$1" $f "$2") > "$W/out.json" 2> "$W/err"; RC=$?; }
for sh in bash zsh; do
  command -v "$sh" > /dev/null 2>&1 || { echo "SKIP: $sh is not installed" >&2; continue; }
  for sub in detect record; do
    clean; run_block "$sh" "$W/$sub.sh"
    assert_eq "$sh, $sub as it is written: stops, prints nothing, asks nobody" "2||0" "$RC|$(cat "$W/out.json")|$(grep -c . "$GH_LOG")"
    assert_grep "… and names the placeholder" "was not filled in" "$(cat "$W/err")"
  done
  sed "s|'<CWD>'|'$H'|; s|'<N>'|'31'|; s|'<OWNER/REPO>'|'acme/tool'|" "$W/detect.sh" > "$W/filled.sh"; run_block "$sh" "$W/filled.sh"
  assert_eq "$sh, detect filled in: the answer" "0|n/a|no plugin touched (skipped)" "$RC|$(field type)|$(field detected)"
  sed "s|'<OWNER/REPO>'|'acme/tool'|; s|'<COMMENT_ID>'|'77'|; s|'<FILE>'|'$(field saved)'|; s|'<SCRUB>'|'light'|" "$W/record.sh" > "$W/filled.sh"; run_block "$sh" "$W/filled.sh"
  assert_eq "$sh, record filled in: the comment is sent" "0|edit-comment 77 --repo acme/tool --body-file FILE --scrub-attested light " "$RC|$(sent | head -1)"
  sed "s|'<[A-Z/]*>'|'-x'|g" "$W/detect.sh" > "$W/filled.sh"; run_block "$sh" "$W/filled.sh"
  assert_eq "$sh, detect with values that begin with -: an answer" "0|n/a" "$RC|$(field type)"
done
for flag in --cwd --issue --github-repo --repo-root; do
  args=(--cwd "$H" --issue 7 --github-repo acme/tool --repo-root "$H"); for i in 0 2 4 6; do [ "${args[$i]}" != "$flag" ] || args[$((i+1))]="<VALUE>"; done
  clean; sync "$H" A=1 -- detect "${args[@]}"
  assert_eq "detect with a placeholder left in $flag: exit 2, nothing on stdout, and the name of the value" "2||distribution-sync: $flag was not filled in" "$RC|$(cat "$W/out.json")|$(cut -d: -f1,2 "$W/err")"
done
step65="$(sed -n '/^### Step 6\.5/,/^### Step 6\.7/p' "$SKILL")"
assert_eq "the skill writes every value as --name='value': after a blank, one that begins with - is an option" "" \
  "$(grep -oE -- "--(cwd|issue|github-repo|repo|comment-id|detected|scrub-attested|choice|candidate|note|mention-attested) ['<a-z][^ ]*|--(choice|candidate|note|mention-attested)=[^'][^ ]*" <<< "$step65")"
assert_grep "nothing to sync: the skill goes on with Step 6.7" "then the next step, 6.7" "$step65"
assert_grep "remote CI is not green: the same" "go on with the next step, 6.7" "$step65"; refute_grep "… and nothing names Step 7" "Step 7" "$step65"
for f in "$SKILL" "$REF"; do
  for gone in 'patch_closing_comment_append' 'has_binary_wrapper() {' 'infer_distribution_type() {' 'MARKET_SCAN' 'CHAIN_DESC'; do
    refute_output_grep "${f##*/}: no copy of the script is left: $gone" "$gone" "$f"
  done
  assert_output_grep "${f##*/}: names the script" 'scripts/distribution-sync.py' "$f"
done

echo "E. any one line, as the answer and as a note"
# spectra-scenario: distribution-detection / the person answers the question / any one line is written as it is
Q="'\\''"   # a quote inside the quotes, as the skill says to write it
add() { # <option> <text>: the option as the skill writes it, the text in the place of its placeholder
  local o; o="$(grep -oE -- "--$1[= ]'<[^>]*>'" <<< "$step65" | sort -u)"; printf " %s'%s'" "${o%%\'*}" "${2//\'/$Q}"; }
line() { # <shell> <answer> <note>: the command of the skill, with the two and a second note added → RC
  after "$R/sh-cli" 7; clean
  { sed "s|'<OWNER/REPO>'|'acme/tool'|; s|'<COMMENT_ID>'|'77'|; s|'<FILE>'|'$SAVED'|; s|'<SCRUB>'|'warn'|" "$W/record.sh" | tr -d '\n'
    add choice "$2"; add note "$3"; add note "a second note"; echo; } > "$W/filled.sh"
  run_block "$1" "$W/filled.sh"; }
utf8() { python3 -I -c 'import sys; sys.stdout.buffer.write(sys.stdin.buffer.read().decode("utf-8", "replace").encode("utf-8"))'; }
ASCII="$(python3 -I -c 'import sys; sys.stdout.buffer.write(bytes(b for b in range(1, 128) if b not in b"\n\r<>"))')"
BYTES="$(printf 'only the \351 binary \303')"
for t in "$(printf 'only\tthe binary')" "$ASCII" -none --note -- "-have the binary only" "- only the binary" "先發 binary → 再發 plugin" "$BYTES"; do
  USER_CHOICE="$t" before "$R/sh-cli" 7
  want="$(printf '%s' "${SENT%"- **At**: TIME"}- $t
- a second note
- **At**: TIME" | utf8)"
  for sh in bash zsh; do
    command -v "$sh" > /dev/null 2>&1 || continue
    line "$sh" "$t" "$t"
    assert_eq "$sh: the comment of the old bash, and both notes before the time: $(printf %s "$t" | LC_ALL=C tr -c ' -~' '?' | cut -c1-60)" "0|$want" "$RC|$(sent)"
  done
done
assert_grep "a byte that is no UTF-8 is written as U+FFFD, which gh-egress.sh can send" "- **Choice**: only the � binary �" "$(sent)"
for t in "two
lines" "a line break at the end
" "$(printf 'two\rlines')" "" "binary -> plugin" "a < b"; do
  for sh in bash zsh; do
    command -v "$sh" > /dev/null 2>&1 || continue
    for o in choice note; do
      if [ "$o" = choice ]; then line "$sh" "$t" "a note"; else line "$sh" skip "$t"; fi
      assert_eq "$sh: --$o is refused, nothing read, nothing sent: $(printf %s "$t" | tr '\n\r' '??')" "2|0|" "$RC|$(grep -c . "$GH_LOG")|$(sent)"
      assert_grep "… and the message names it" "$o" "$(grep -v '^usage\|^  ' "$W/err")"
    done
  done
done

print_summary "distribution-sync (#781)"

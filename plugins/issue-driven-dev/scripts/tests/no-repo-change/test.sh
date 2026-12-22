#!/usr/bin/env bash
# no-repo-change suite (#866) — when is "done, and nothing changed in the repository" believed?
# Real git (a local bare origin), a stand-in gh that serves the REST paths the helper reads.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../../no-repo-change.py"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
mkdir -p "$W/bin" "$W/hub/o"
cat > "$W/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$2" in
  repos/o/r/issues/*/comments*) [ -f "$FX/comments.json" ] || { echo "gh: HTTP 502" >&2; exit 1; }; cat "$FX/comments.json" ;;
  repos/o/r/issues/*) printf '{"created_at":"2026-01-01T00:00:00Z"}\n' ;;
  repos/*/pulls\?state=open*) cat "$FX/open.json" ;;
  repos/*/pulls\?state=closed*) [ -f "$FX/fail" ] && { echo "gh: HTTP 502" >&2; exit 1; }; cat "$FX/closed.json" ;;
  *) echo "unexpected gh $*" >&2; exit 1 ;;
esac
GH
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/bin/gh"
export IDD_GH_BIN="$W/bin/gh" FX="$W/fx" IDD_CLOSE_STAGE_TEST=1; mkdir -p "$FX"
O="$W/hub/o/r"; C="$W/clone"
git_fixture_init "$O" --bare -b main; git_fixture_init "$C" -b main; git -C "$C" remote add origin "$O"
git -C "$C" commit -q --allow-empty -m "base (#70)"; git -C "$C" push -q origin main 2>/dev/null

L='**Repository change**: none'; DONE='- [x] the folders are gone'
ic() { # association text… → the comments of the issue: an Implementation Complete with these lines
  python3 -I - "$FX/comments.json" "$@" <<'PY'
import json, sys
body = "\n".join(["<!-- idd:comment type=implementation-complete -->", "## Implementation Complete", "", "**Spec**: no behaviour change", "", *sys.argv[3:]])
json.dump([{"id": 1, "body": body, "author_association": sys.argv[2], "created_at": "2026-01-02T00:00:00Z"}], open(sys.argv[1], "w"))
PY
}
pr() { # merged_at-as-JSON body → a list with one pull request
  printf '[{"number":9,"created_at":"2026-01-02T00:00:00Z","merged_at":%s,"body":"%s","head":{"ref":"x","sha":"%s"}}]' "$1" "$2" "$(printf 'a%.0s' $(seq 40))"
}
fresh() { echo '[]' > "$FX/open.json"; echo '[]' > "$FX/closed.json"; rm -f "$FX/fail"; ic OWNER "$L" "" "$DONE"; }
ask() { OUT=$(python3 -I "$SCRIPT" --repo o/r --issue 7 --cwd "${1:-$C}" 2>"$W/err"); RC=$?; }
says() { # name word exit
  assert_eq "$1: $2" "$2 $3" "$(printf '%s' "$OUT" | sed -n 's/^repository change: \([a-z-]*\) — .*/\1/p') $RC"
}

# spec-example: idd-close-routing-outcome / when no change in the repository is believed
fresh; ask; says "the line, every item ticked, no commit, no pull request" none 0
fresh; ic OWNER "$DONE"; ask; says "no such line" not-declared 1
fresh; ic OWNER "$L" "$L" "$DONE"; ask; says "the line twice" not-declared 1
fresh; ic OWNER '**Repository change**: README only' "$DONE"; ask; says "another value" not-declared 1
fresh; ic OWNER '```' "$L" '```' "$DONE"; ask; says "the line in a code fence" not-declared 1
fresh; ic NONE "$L" "$DONE"; ask; says "a comment of an account without a role in the repository" not-declared 1
fresh; echo '[]' > "$FX/comments.json"; ask; says "no Implementation Complete" not-declared 1
fresh; rm "$FX/comments.json"; ask; says "the comments cannot be read" unread 1
fresh; ic OWNER "$L"; ask; says "no checklist" refuted 1
for box in ' ' '~' '-'; do fresh; ic OWNER "$L" "$DONE" "- [$box] the rest"; ask; says "an item [$box]" refuted 1; done
for item in "1. [ ] accept it" "2) [ ] accept it" "> - [ ] accept it"; do fresh; ic OWNER "$L" "$DONE" "$item"; ask; says "an item '$item'" refuted 1; done
fresh; ic OWNER "$L" "1. [x] all of it"; ask; says "an ordered item that is ticked" none 0
fresh; pr null "Refs #7" > "$FX/open.json"; ask; says "an open pull request declares it" refuted 1
fresh; pr '"2026-01-03T00:00:00Z"' "Closes #7" > "$FX/closed.json"; ask; says "a merged pull request declares it" refuted 1
fresh; pr null "see #7" > "$FX/open.json"; ask; says "a pull request that only mentions it" none 0
fresh; touch "$FX/fail"; ask; says "the pull requests cannot be read" unread 1
git -C "$C" commit -q --allow-empty -m "second"; git -C "$C" push -q origin main 2>/dev/null   # a clone of one commit is not shallow
fresh; git clone -q --depth 1 "file://$O" "$W/shallow" 2>/dev/null; git -C "$W/shallow" remote set-url origin "$O"
ask "$W/shallow"; says "a shallow clone" unread 1
fresh; git clone -q "$O" "$W/noorigin" 2>/dev/null; git -C "$W/noorigin" remote remove origin; ask "$W/noorigin"; says "a clone without origin" unread 1
git -C "$C" checkout -q -b wip; git -C "$C" commit -q --allow-empty -m "wip (#7)"; git -C "$C" checkout -q main
fresh; ask; says "a commit on a local branch cites it" refuted 1
git -C "$C" branch -q -D wip
git clone -q "$O" "$W/other" 2>/dev/null; git -C "$W/other" commit -q --allow-empty -m "done, see o/r#7"; git -C "$W/other" push -q origin main 2>/dev/null
fresh; ask; says "a commit on origin that was not fetched yet cites it as o/r#7" refuted 1

usage() { python3 -I "$SCRIPT" "$@" > "$W/out" 2>/dev/null; assert_exit "usage error: $*" 2 "$?"; assert_eq "… nothing on stdout" "" "$(cat "$W/out")"; }
usage --repo o/r --issue 7
usage --repo o/r --issue x --cwd "$C"
usage --repo nope --issue 7 --cwd "$C"
assert_output_grep "the spec contract names the line" "$L" "$HERE/../../../references/spec-wrapper.md"
assert_output_grep "the template of the Implementation Complete has it" "$L" "$HERE/../../../skills/idd-implement/SKILL.md"
print_summary "no-repo-change"

#!/usr/bin/env bash
# test.sh — scripts/find-idd-config.sh: which IDD configuration is in effect, and which repository it targets (#830).
#
# Five places walked up for the configuration with their own copy of the code (idd-issue, idd-all, idd-clarify,
# idd-verify, config-protocol.md), and process-attachments.sh with a sixth that had been corrected (#636). The copies
# took the first file they met, also the one of another repository around this one: the issue was opened there.
#
# Real git repositories under a temporary HOME; nothing reaches the network.
# spec-example: idd-config-lookup / which configuration is in effect
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SCRIPT="$PLUGIN/scripts/find-idd-config.sh"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"
git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1; W="$(cd "$W" && pwd -P)"
trap 'cd /; rm -rf "$W"; git_fixture_cleanup' EXIT
export HOME="$W/home"; mkdir -p "$HOME"; unset GH_HOST CLAUDE_CODE_REMOTE

repo() { git_fixture_init "$1"; [ -z "${2:-}" ] || git -C "$1" remote add origin "$2"; }   # dir origin
conf() { mkdir -p "$1/.claude/.idd"; printf '%s\n' "$2" > "$1/.claude/.idd/local.json"; }   # dir json
old()  { mkdir -p "$1/.claude"; printf '%s\n' "$2" > "$1/.claude/issue-driven-dev.local.json"; }
md()   { mkdir -p "$1/.claude"; printf -- '---\n%s\n---\n' "$2" > "$1/.claude/issue-driven-dev.local.md"; }
ask()  { local d="$1"; shift; OUT=$(cd "$d" && bash "$SCRIPT" "$@" 2> "$W/err"); RC=$?; }
is()   { assert_eq "$1" "$2" "$RC|${OUT#"$W/"}"; }

C=".claude/.idd/local.json"
U="$W/outer"; repo "$U" "https://github.com/outer-owner/outer.git"; conf "$U" '{"github_repo":"outer-owner/outer","pr_policy":"always"}'
mkdir -p "$U/docs/deep"
ask "$U/docs/deep" path; is "a1 inside the repository: its configuration" "0|outer/$C"
ask "$U/docs/deep" repo; is "a2 ...and its github_repo" "0|outer-owner/outer"
ask / path --cwd "$U/docs"; is "a3 --cwd is where the walk starts" "0|outer/$C"

I="$U/tools/inner"; repo "$I" "https://github.com/inner-owner/inner.git"; mkdir -p "$I/src"
ask "$I/src" path; is "b1 another repository inside it, without a configuration: none" "1|"
assert_output_grep "b2 ...and stderr names the one that was not used" "the IDD configuration in $U is not this repository" "$W/err"
ask "$I/src" repo; is "b3 ...its own origin is the target" "0|inner-owner/inner"
ask "$I/src" repo --configured; is "b4 ...which no configuration names" "1|"
# spec-example: idd-config-lookup / where the target comes from
ask "$U/docs" repo --source; is "s1 --source: the file that names it" "0|outer/$C"
ask "$I/src" repo --source; is "s2 ...or the origin" "0|origin"
ask "$I/src" repo --configured --source; is "s3 ...with --configured only a file" "1|"
conf "$I" '{"ci":{"mode":"remote"}}'
ask "$I/src" path; is "b5 a configuration without github_repo is still the one in effect" "0|outer/tools/inner/$C"
ask "$I/src" repo; is "b6 ...and the target is the origin, not the outer repository" "0|inner-owner/inner"
rm -rf "$I/.claude"; old "$I" '{"github_repo":"legacy-owner/legacy"}'
ask "$I/src" path; is "b7 the legacy file is read" "0|outer/tools/inner/.claude/issue-driven-dev.local.json"
conf "$I" '{"github_repo":"new-owner/new"}'
ask "$I/src" path; is "b8 ...the new one wins at the same level" "0|outer/tools/inner/$C"
rm -rf "$I/.claude"; md "$I" 'github_repo: md-owner/md'
ask "$I/src" path; is "b9 the legacy .md is no JSON file to hand on" "1|"
assert_output_grep "b10 ...stderr says so" "issue-driven-dev.local.md" "$W/err"
ask "$I/src" repo; is "b11 ...its github_repo is the target" "0|md-owner/md"
ask "$I/src" repo --source; is "s4 ...and --source names the .md" "0|outer/tools/inner/.claude/issue-driven-dev.local.md"
conf "$I" '{"pr_policy":"always"}'; ask "$I/src" repo --source; is "s5 ...also beside a JSON file that names no repository" "0|outer/tools/inner/.claude/issue-driven-dev.local.md"
rm -rf "$I/.claude/.idd"

T="$U/.claude/worktrees/wt"; mkdir -p "$U/.claude/worktrees"; repo "$T" "git@github.com:Outer-Owner/Outer.git"
ask "$T" path; is "c1 another clone of the same repository below it: the configuration holds" "0|outer/$C"
ask "$T" repo; is "c2 ...and its target" "0|outer-owner/outer"
conf "$U" '{"pr_policy":"always"}'
ask "$T" path; is "c3 ...also when it names no github_repo" "0|outer/$C"
ask "$T" repo; is "c4 ...then the target is the origin" "0|Outer-Owner/Outer"

P="$W/ws"; mkdir -p "$P"; conf "$P" '{"github_repo":"ws-owner/ws"}'; repo "$P/proj" "https://github.com/proj-owner/proj.git"
ask "$P/proj" path; is "d1 a plain directory above a repository: its configuration is not used" "1|"
ask "$P/proj" repo; is "d2 ...the repository's origin is the target" "0|proj-owner/proj"
mkdir -p "$P/notes"
ask "$P/notes" path; is "d3 in no repository: the plain walk up" "0|ws/$C"
ask "$P/notes" repo; is "d4 ...and its target" "0|ws-owner/ws"
mkdir -p "$W/home/x"; ask "$W/home/x" path; is "d5 nothing up to HOME: none" "1|"
assert_eq "d6 ...and nothing to say about it" "" "$(cat "$W/err")"

# a submodule of the outer repository
S="$W/libsrc"; repo "$S" ""; git -C "$S" -c user.email=t@example.test -c user.name=t commit -q --allow-empty -m x
conf "$U" '{"github_repo":"outer-owner/outer"}'
git -C "$U" -c protocol.file.allow=always submodule add -q "$S" lib >/dev/null 2>&1
git -C "$U/lib" remote set-url origin "https://github.com/lib-owner/lib.git"
ask "$U/lib" path; is "e1 a submodule: the configuration of the superproject is not its own" "1|"
ask "$U/lib" repo; is "e2 ...its origin is the target" "0|lib-owner/lib"
conf "$U" '{"github_repo":"outer-owner/outer","submodules":"off"}'
ask "$U/lib" path; is "e3 submodules off: the configuration of the superproject" "0|outer/$C"
ask "$U/lib" repo; is "e4 ...and its target" "0|outer-owner/outer"
ask "$U/tools/inner" path; is "e5 ...which does not reach a clone that is no submodule" "1|"

N="$W/none"; repo "$N" ""
ask "$N" repo; is "f1 no configuration and no origin: none" "1|"
for bad in "" "where" "path --cwd" "path --cwd $W/missing" "path extra" "path --configured" "path --source"; do
  # shellcheck disable=SC2086
  ask "$W" $bad; is "f2 wrong call [$bad]: exit 2" "2|"
done

echo "── a cloud session: the git proxy stands for github.com (#960) ──"
# spec-example: idd-config-lookup / an origin at the git proxy of a cloud session
Q="$W/proxied"; repo "$Q" "x"
asked() { git -C "$Q" remote set-url origin "$2"; OUT=$(cd "$Q" && env CLAUDE_CODE_REMOTE="$1" ${3:+GH_HOST="$3"} bash "$SCRIPT" repo 2> "$W/err"); RC=$?; }   # CLAUDE_CODE_REMOTE url [GH_HOST]
while read -r remote url want; do
  asked "$remote" "$url"; is "p1 CLAUDE_CODE_REMOTE=$remote, $url" "${want/none/1|}"
  refute_output_grep "p2 ...without printing what is before the @" "local_proxy" "$W/err"
done <<'ROWS'
true http://local_proxy@127.0.0.1:41729/git/p-owner/p 0|p-owner/p
true http://localhost/p-owner/p.git 0|p-owner/p
true https://github.com/p-owner/p.git 0|p-owner/p
true http://127.0.0.1.example.com/git/p-owner/p none
true http://proxy.example.com/git/p-owner/p none
true http://127.0.0.1:41729/git/p-owner/.. none
1 http://local_proxy@127.0.0.1:41729/git/p-owner/p none
false http://localhost/p-owner/p.git none
ROWS
asked true "http://127.0.0.1:41729/git/p-owner/p" ghe.example.com; is "p3 gh asks another host: the proxy is not that one" "1|"
conf "$U" '{"github_repo":"outer-owner/outer"}'; git -C "$T" remote set-url origin "http://127.0.0.1:41729/git/outer-owner/outer"
OUT=$(cd "$T" && CLAUDE_CODE_REMOTE=true bash "$SCRIPT" path 2> /dev/null); RC=$?
is "p4 another clone of the same repository, one origin at the proxy: the configuration holds" "0|outer/$C"
git -C "$T" remote set-url origin "git@github.com:Outer-Owner/Outer.git"; conf "$U" '{"github_repo":"outer-owner/outer","submodules":"off"}'

echo "── it cannot be told: exit 3, with the file or the reason (the caller stops) ──"
# spec-example: idd-config-lookup / when the lookup stops
stops() { # name dir needle-in-stderr
  local w
  for w in path repo "repo --configured"; do
    # shellcheck disable=SC2086
    ask "$2" $w; is "$1 [$w]: exit 3, no answer" "3|"
    assert_output_grep "$1 [$w]: ...stderr names it" "$3" "$W/err"
  done
}
B="$W/bad"; repo "$B" "https://github.com/bad-owner/bad.git"; mkdir -p "$B/src"; conf "$B" '{"github_repo":"top-owner/top"}'
for text in '{not json' '[1]' 'null' '"x"' ''; do
  conf "$B/src" "$text"; stops "i1 [$text] as the nearest configuration" "$B/src" "$B/src/$C"
done
rm -rf "$B/src/.claude"; old "$B" '{oops'; ask "$B" path; is "i2 a file that is not looked at does not matter" "0|bad/$C"
rm -f "$B/$C"; stops "i3 the legacy file" "$B" "issue-driven-dev.local.json"
rm -rf "$B/.claude"; mkdir -p "$B/.claude/.idd/local.json"; stops "i4 a directory of that name" "$B" "$B/$C"
rm -rf "$B/.claude"; mkdir -p "$B/.claude/.idd"; ln -s "$W/gone" "$B/$C"; stops "i5 a link that leads nowhere" "$B" "$B/$C"
rm -rf "$B/.claude"; conf "$B" '{"github_repo":"top-owner/top"}'
mkdir -p "$W/nojq"; for x in bash git python3 dirname basename head sed tr cat env uname; do p=$(command -v "$x") && ln -sf "$p" "$W/nojq/$x"; done
OUT=$(cd "$B" && PATH="$W/nojq" "$BASH" "$SCRIPT" repo 2> "$W/err"); RC=$?
is "i6 without jq: exit 3" "3|"; assert_output_grep "i7 ...stderr says so" "jq" "$W/err"
# the legacy .md: what cannot be read is not "no github_repo"
M="$W/mdrepo"; repo "$M" "https://github.com/m-owner/m.git"; mkdir -p "$M/.claude"; F="$M/.claude/issue-driven-dev.local.md"
printf -- '---\ngithub_repo: md-owner/md\n' > "$F"
ask "$M" repo; is "j1 a front matter that does not end" "3|"; assert_output_grep "j2 ...the file is named" "$F" "$W/err"
printf -- '---\ngithub_repo: \377\376\n---\n' > "$F"; ask "$M" repo; is "j3 not UTF-8" "3|"
printf 'notes only\n' > "$F"; ask "$M" repo; is "j4 no front matter: it names nothing" "0|m-owner/m"
printf -- '---\nother: x\n---\ngithub_repo: body/text\n' > "$F"; ask "$M" repo; is "j5 a front matter without the key" "0|m-owner/m"
printf -- '---\ngithub_repo: md-owner/md\n---\n' > "$F"; ask "$M" repo; is "j6 the key" "0|md-owner/md"
mkdir -p "$W/nopy"; for x in bash git jq dirname basename head sed tr cat env uname awk; do p=$(command -v "$x") && ln -sf "$p" "$W/nopy/$x"; done
OUT=$(cd "$M" && PATH="$W/nopy" "$BASH" "$SCRIPT" repo 2> "$W/err"); RC=$?
is "j7 without python3 the .md is not read: exit 3" "3|"; assert_output_grep "j8 ...the file is named" "$F" "$W/err"
rm -f "$F"; OUT=$(cd "$M" && PATH="$W/nopy" "$BASH" "$SCRIPT" repo 2> "$W/err"); RC=$?
is "j9 ...nor the origin: exit 3, not \"none\"" "3|"; refute_output_grep "j10 ...without printing the URL" "m-owner" "$W/err"
# git that fails after it found the repository
mkdir -p "$W/badgit"; { printf '#!/usr/bin/env bash\nREAL=%q\n' "$(command -v git)"; cat <<'SHIM'
case " $* " in *" $GIT_BREAK "*) echo "fatal: stub" >&2; exit 128 ;; esac
exec "$REAL" "$@"
SHIM
} > "$W/git.shim"; install -m 755 "$W/git.shim" "$W/badgit/git"
for what in "remote" "get-url" "--show-superproject-working-tree"; do
  OUT=$(cd "$U/lib" && GIT_BREAK="$what" PATH="$W/badgit:$PATH" bash "$SCRIPT" repo 2> "$W/err"); RC=$?
  is "j11 git fails at [$what]: exit 3" "3|"
done
OUT=$(cd "$N" && bash "$SCRIPT" repo 2>/dev/null); RC=$?; is "j12 a repository that has no origin is none, not a failure" "1|"
OUT=$(cd "$M" && env -u HOME bash "$SCRIPT" repo 2>/dev/null); RC=$?; is "j13 without HOME" "0|m-owner/m"
if [ "$(id -u)" != 0 ]; then
  rm -rf "$M/.claude"; install -d -m 000 "$M/.claude"; stops "j14 a .claude that cannot be searched" "$M" "$M/.claude"
  # rmdir, not rm -rf: the rm of the macOS on the CI runner opens the folder first, and cannot (#532). k3 uses the place.
  require "j15 the folder of j14 is gone" rmdir "$M/.claude"
fi

# the configuration of the superproject, and one that concerns nobody here
conf "$U" '{broken'
stops "i8 submodule: the superproject's configuration decides and cannot be read" "$U/lib" "outer/$C"
stops "i9 another clone of the same repository" "$T" "outer/$C"
rm -rf "$I/.claude"
ask "$I" repo; is "i10 another repository inside it is not concerned" "0|inner-owner/inner"
conf "$U" '{"github_repo":"outer-owner/outer","submodules":"off"}'
# a .git that git cannot read: not "in no repository"
G="$W/ws/broken"; mkdir -p "$G/src"; printf 'gitdir: %s\n' "$W/no-such-dir" > "$G/.git"
stops "i11 a .git above that git cannot read" "$G/src" "$G holds a .git"
OUT=$(cd "$G/src" && GIT_CEILING_DIRECTORIES="/nowhere:$G" bash "$SCRIPT" repo 2>/dev/null); RC=$?
is "i12 ...unless git was told not to look there: in no repository" "0|ws-owner/ws"

# git passes over a .git directory that is no repository and answers with the one around it
mkdir -p "$U/half/.git" "$U/half/src"
assert_eq "k1 (git itself answers with the outer repository)" "$U" "$(git -C "$U/half/src" rev-parse --show-toplevel)"
stops "k2 an incomplete .git between the directory and the repository git names" "$U/half/src" "$U/half holds a .git"
rm -rf "$U/half"
rm -rf "$M/.claude"; for text in '{"github_repo":"a-owner/a"}{"github_repo":"b-owner/b"}' '{"github_repo":"a-owner/a"} 1'; do
  conf "$M" "$text"; stops "k3 more than one value in the file [$text]" "$M" "$M/$C"
done

echo "── nobody keeps a copy of the walk ──"
for f in skills/idd-issue/SKILL.md skills/idd-all/SKILL.md skills/idd-clarify/SKILL.md skills/idd-verify/SKILL.md references/config-protocol.md scripts/process-attachments.sh scripts/check-closed-without-summary.sh; do
  require "g1 $f calls the script" grep -q 'find-idd-config.sh' "$PLUGIN/$f"
done
assert_eq "g2 no other walk up for the configuration in skills, references and scripts" "" \
  "$(cd "$PLUGIN" && grep -rnE 'dirname "\$(dir|DIR|d)"' skills references rules | cut -d: -f1,2)"
refute "g3 find_idd_config is gone" grep -rq 'find_idd_config' "$PLUGIN/skills" "$PLUGIN/references" "$PLUGIN/rules"

# the blocks of idd-all and idd-clarify, run as written
block() { awk -v a="$2" -v b="$3" 'index($0, a) { f = 1 } f { print } f && index($0, b) { exit }' "$1"; }
block "$PLUGIN/skills/idd-all/SKILL.md" '# 4. CONFIG_PATH' 'esac' > "$W/all.sh"
echo 'printf "%s" "$CONFIG_PATH"' >> "$W/all.sh"
block "$PLUGIN/skills/idd-clarify/SKILL.md" 'GITHUB_REPO=$(bash' 'abort' > "$W/clar.sh"
echo 'printf "%s" "$GITHUB_REPO"' >> "$W/clar.sh"
runb() { OUT=$(cd / && CLAUDE_PLUGIN_ROOT="$PLUGIN" CWD="$2" bash -c 'abort() { echo "ABORT" ; exit 9; }; . "$0"' "$1" 2>/dev/null); RC=$?; }
runb "$W/all.sh" "$U/docs"; is "h1 idd-all: the configuration of the repository" "0|outer/$C"
rm -rf "$I/.claude"
runb "$W/all.sh" "$I"; is "h2 idd-all: none for the repository inside it, and the block goes on" "0|"
conf "$I" '{broken'
runb "$W/all.sh" "$I"; is "h5 idd-all: a configuration it cannot read stops it" "9|ABORT"
runb "$W/clar.sh" "$I"; is "h6 idd-clarify: the same" "9|ABORT"
rm -rf "$I/.claude"
awk '/^CONFIG_PATH=\$\(bash/ { f = 1 } f && /^```/ { exit } f' "$PLUGIN/skills/idd-issue/SKILL.md" > "$W/issue.sh"; echo 'printf "go %s" "$CONFIG_PATH"' >> "$W/issue.sh"
awk '/^CONFIG_PATH=\$\(bash/ { f = 1 } f && /^AUTO_TAG/ { exit } f' "$PLUGIN/skills/idd-verify/SKILL.md" > "$W/verify.sh"; echo 'printf "go %s" "$CONFIG_PATH"' >> "$W/verify.sh"
runp() { OUT=$(cd "$2" && CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$1" 2>/dev/null); RC=$?; }
for s in issue verify; do
  runp "$W/$s.sh" "$I"; is "h7 idd-$s: no configuration, it goes on" "0|go "
  conf "$I" '{broken'; runp "$W/$s.sh" "$I"; refute_grep "h8 idd-$s: one that cannot be read, it does not go on" "go" "$OUT"; rm -rf "$I/.claude"
done
OUT=$(cd "$B" && printf '{broken' > "$B/$C" && bash "$PLUGIN/scripts/check-closed-without-summary.sh" 2>&1); RC=$?
assert_grep "h9 check-closed-without-summary: it stops and names the file" "$C" "$OUT"
assert_grep "h10 ...and says that it did not check" "not checked" "$OUT"
runb "$W/clar.sh" "$I"; is "h3 idd-clarify: the inner repository" "0|inner-owner/inner"
runb "$W/clar.sh" "$N"; is "h4 idd-clarify: no target, it stops" "9|ABORT"

print_summary "find-idd-config"

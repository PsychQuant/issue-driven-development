#!/usr/bin/env bash
# config-cloud — /idd-config in a Claude Code cloud session (#960, capability cloud-session-runtime).
#
#   detect    the first block of `init`: fork, upstream and write access, in a cloud session and locally; it stops when
#             GitHub did not say
#   keep      the block before `init` writes: is a file needed, and what is said about keeping it
#   write     the two blocks that write the file: the same bytes as before #960
#   lookup    the block of `show` and `which`, with an origin at the git proxy of the session
#   validate  the block that looks each repository up
#   text      every block of the skill that calls porcelain sources the layer
#
# The blocks of skills/idd-config/SKILL.md run as written. As in a real run, ${CLAUDE_PLUGIN_ROOT} is replaced in the text of
# a block and is NOT in its environment (#401). In a cloud session `gh` is the stand-in of the cloud-session suite, which
# answers REST and refuses porcelain, GraphQL and search; locally it is a stand-in that answers porcelain. No network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-config/SKILL.md"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1; W="$(cd "$W" && pwd -P)"
trap 'cd /; rm -rf "$W"; git_fixture_cleanup' EXIT
export HOME="$W/home" PYTHONDONTWRITEBYTECODE=1; mkdir -p "$HOME" "$W/cloud" "$W/local" "$W/gh"
unset CLAUDE_PLUGIN_ROOT IDD_GH_BIN GH_TOKEN GH_REPO GH_HOST CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED
export CLOUD_GH="$W/gh"
printf '#!/usr/bin/env bash\nexec python3 "%s" "$@"\n' "$HERE/../cloud-session/fake-gh.py" > "$W/cloud/gh"
# gh as a local session has it: `repo view` answers as gh 2.89 exports it (`parent` has id, name and owner, and no
# nameWithOwner), from the same repositories; a repository that is not there is an error
cat > "$W/local/gh" <<'GH'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
if a[:2] == ["api", "user"]:
    print("me"); sys.exit(0)
if a[:2] != ["repo", "view"]:
    sys.exit("local gh: unexpected call " + " ".join(a))
r = json.load(open(os.path.join(os.environ["CLOUD_GH"], "state.json")))["repos"].get(a[2])
if r is None:
    sys.exit("GraphQL: Could not resolve to a Repository with the name '" + a[2] + "'. (repository)")
p = r.get("permissions") or {}
have = {"nameWithOwner": r["full_name"], "isFork": r["fork"],
        "viewerPermission": next((v for k, v in (("admin", "ADMIN"), ("push", "WRITE"), ("pull", "READ")) if p.get(k)), ""),
        "parent": r.get("parent") and {"id": "R_1", "name": r["parent"]["name"], "owner": {"id": "U_1", "login": r["parent"]["owner"]["login"]}}}
print(json.dumps({f: have[f] for f in a[a.index("--json") + 1].split(",")}))
GH
chmod +x "$W/cloud/gh" "$W/local/gh"
python3 -I - "$CLOUD_GH/state.json" <<'PY'
import json, sys
def repo(name, perms, parent=None):
    r = {"full_name": name, "name": name.split("/")[1], "fork": parent is not None, "private": False, "default_branch": "main", "permissions": perms}
    if parent:
        r["parent"] = {"full_name": parent, "name": parent.split("/")[1], "owner": {"login": parent.split("/")[0]}}
    return r
admin = {"admin": True, "push": True, "pull": True}
repos = [repo("me/own", admin), repo("org/team", {"push": True, "pull": True}), repo("me/forked", admin, "up/stream"),
         repo("else/where", {"pull": True}), repo("org/silent", None)]
json.dump({"repo": {}, "repos": {r["full_name"]: r for r in repos}, "issues": {}, "comments": {}, "pulls": []}, open(sys.argv[1], "w"))
PY
calls() { cat "$CLOUD_GH/calls.log" 2>/dev/null; }

block() { # needle → $W/block.sh: the first fenced bash block of the skill that holds it, with the plugin's folder written in
  awk -v needle="$1" '/^```bash$/ { buf = ""; on = 1; next }
       on && /^```$/ { if (index(buf, needle)) { printf "%s", buf; found = 1; exit } on = 0; next }
       on { buf = buf $0 "\n" }
       END { exit found ? 0 : 1 }' "$SKILL" > "$W/raw.sh" || { fail_with "the skill has a block with: $1" "none"; return 1; }
  python3 -I - "$W/raw.sh" "$PLUGIN" > "$W/block.sh" <<'PY'
import sys
sys.stdout.write(open(sys.argv[1], encoding="utf-8").read().replace("${CLAUDE_PLUGIN_ROOT}", sys.argv[2]))
PY
}
run() { # place directory [sed expression…] → OUT (stdout), $W/err, RC; PATH holds the gh of the place
  local place="$1" dir="$2" e remote=""; shift 2
  local -a args; args=(-e '')
  for e in "$@"; do args+=(-e "$e"); done
  sed "${args[@]}" "$W/block.sh" > "$W/run.sh"
  [ "$place" = local ] || remote=true
  : > "$CLOUD_GH/calls.log"
  OUT="$(cd "$dir" && PATH="$W/$place:$PATH" CLAUDE_CODE_REMOTE="$remote" "${SH:-bash}" "$W/run.sh" 2> "$W/err")"; RC=$?
}
fail_with() { assert_eq "$1" "" "$2"; }
clone() { rm -rf "$W/$1"; git_fixture_init "$W/$1"; [ -z "$2" ] || git -C "$W/$1" remote add origin "$2"; }   # name origin
files() { (cd "$1" && find . -path ./.git/objects -prune -o -type f -print | sort | while IFS= read -r f; do cksum "$f"; done); }

echo "config-cloud: init, the detection"
block 'IS_THIRD_PARTY=false' || true
# spec-example: cloud-session-runtime / whose repository it is, read over REST
while IFS='|' read -r what repo fork upstream third; do
  clone c "https://github.com/$repo.git"
  run cloud "$W/c"
  assert_eq "cloud, $what" "0|ORIGIN=$repo IS_FORK=$fork UPSTREAM=$upstream IS_THIRD_PARTY=$third" "$RC|$OUT"
  assert_eq "… and no call was refused" "" "$(calls | grep '^REJECT')"
  run local "$W/c"
  # gh gives no nameWithOwner of the parent, so UPSTREAM is empty locally; the rest is the same
  assert_eq "local, $what: the same" "0|ORIGIN=$repo IS_FORK=$fork UPSTREAM= IS_THIRD_PARTY=$third" "$RC|$OUT"
done <<'ROWS'
the person's own repository|me/own|false||false
a repository of an organization the person can write to|org/team|false||false
a fork|me/forked|true|up/stream|false
a repository the person cannot write to|else/where|false||true
ROWS
clone c "http://local_proxy@127.0.0.1:41729/git/org/team"; run cloud "$W/c"
assert_eq "cloud, the origin is the git proxy" "0|ORIGIN=org/team IS_FORK=false UPSTREAM= IS_THIRD_PARTY=false" "$RC|$OUT"
# spec-example: cloud-session-runtime / the URL of origin is never printed
for place in cloud local; do
  while IFS='|' read -r what url want; do
    clone c "$url"; BEFORE="$(files "$W/c")"; run "$place" "$W/c"
    if [ -n "$want" ]; then
      assert_eq "$place, $what: it is read" "0|ORIGIN=$want IS_FORK=false UPSTREAM= IS_THIRD_PARTY=false" "$RC|$OUT"
    else
      assert_eq "$place, $what: init stops" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^Init stopped: ')"
      assert_eq "… GitHub is not asked, nothing is written" "|$BEFORE" "$(calls)|$(files "$W/c")"
    fi
    refute_grep "… no credential is printed" "s3cret" "$OUT $(cat "$W/err")"
    refute_grep "… and no URL" "://" "$OUT $(cat "$W/err")"
  done <<'ROWS'
a credential and a slash at the end|https://me:s3cret@github.com/org/team/|org/team
the same after .git|https://me:s3cret@github.com/org/team.git/|org/team
the same without a user name, two slashes|https://s3cret@github.com/me/own//|me/own
one path part behind a credential|https://s3cret@github.com/team|
no path behind a credential|https://me:s3cret@github.com/|
a query that holds one|https://github.com/org/team?token=s3cret|
ROWS
done
clone c "http://local_proxy@127.0.0.1:41729/git/org/team/"; run cloud "$W/c"
assert_eq "cloud, the git proxy with a slash at the end" "0|ORIGIN=org/team IS_FORK=false UPSTREAM= IS_THIRD_PARTY=false" "$RC|$OUT"
assert_eq "… as find-idd-config.sh reads it" org/team "$(CLAUDE_CODE_REMOTE=true bash "$PLUGIN/scripts/find-idd-config.sh" repo --cwd "$W/c" 2>/dev/null)"
# spec-example: cloud-session-runtime / init stops where GitHub did not say
while IFS='|' read -r what repo needle; do
  clone c "https://github.com/$repo.git"; BEFORE="$(files "$W/c")"
  run cloud "$W/c"
  assert_eq "cloud, $what: init stops, on the line the skill reads" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^Init stopped: ')"
  refute_grep "… and does not say whose it is" "IS_THIRD_PARTY" "$OUT"
  assert_grep "… it gives the reason" "$needle" "$OUT $(cat "$W/err")"
  assert_eq "… no file was written, .git/info/exclude included" "$BEFORE" "$(files "$W/c")"
done <<'ROWS'
a repository that is not attached|far/away|attach the repository
an answer without a permission|org/silent|的權限
ROWS
clone c "https://github.com/me/own.git"; echo user > "$CLOUD_GH/fail"; printf 'repos/me/own\n' >> "$CLOUD_GH/fail"; run cloud "$W/c"
assert_eq "cloud, GitHub answers 404: init stops" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^Init stopped: ')"
echo user > "$CLOUD_GH/fail"; run cloud "$W/c"
assert_eq "cloud, the login cannot be read: the permission decides" "0|ORIGIN=me/own IS_FORK=false UPSTREAM= IS_THIRD_PARTY=false" "$RC|$OUT"
rm -f "$CLOUD_GH/fail"
clone c "https://github.com/far/away.git"; run local "$W/c"
assert_eq "local, a repository that cannot be read: someone else's, as before" "0|ORIGIN=far/away IS_FORK= UPSTREAM= IS_THIRD_PARTY=true" "$RC|$OUT"
assert_output_grep "… and it says so" "applying conservative third-party default" "$W/err"
clone c ""; run cloud "$W/c"; assert_eq "no remote: it says so" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^No git remote found')"
run cloud "$W/c" "s#^ORIGIN=''#ORIGIN='org/team'#"; assert_eq "… the repository the person names is looked up" "0|ORIGIN=org/team IS_FORK=false UPSTREAM= IS_THIRD_PARTY=false" "$RC|$OUT"

echo "config-cloud: init, is a file needed and will it stay"
J=.claude/.idd/local.json; OLD=.claude/issue-driven-dev.local.json
block 'write=no' || true
t() { printf "s#'<OWNER/REPO>'#'%s'#" "$1"; }
conf() { mkdir -p "$W/$1/.claude/.idd"; printf '%s\n' "$2" > "$W/$1/$J"; }
first() { printf '%s\n' "$OUT" | head -n 1; }
clone c "https://github.com/me/own.git"
# spec-example: cloud-session-runtime / what init says before it writes
run cloud "$W/c" "$(t me/own)"; assert_eq "cloud, the target is origin and nothing else is set: no file" "0 write=no" "$RC $(first)"
assert_grep "… because IDD takes origin without one" "沒有設定檔時 IDD 本來就用 origin" "$OUT"
run cloud "$W/c" "$(t up/stream)"; assert_eq "cloud, another target: a file" "0 write=yes" "$RC $(first)"
refute_grep "… and nothing about a fork" "上游" "$OUT"
for says in "commit 並 push" "不替你 commit" "mv $J $OLD" "結束碼 4" "git check-ignore $OLD" "不要 commit 的欄位：ci、verify_forbidden、verify_copy、project_tests.test_command（" "collaborators[].email（個資）"; do assert_grep "… it says: $says" "$says" "$OUT"; done
run cloud "$W/c" "$(t me/own)" "s#TRACKING_UPSTREAM=''#TRACKING_UPSTREAM='up/stream'#"; assert_eq "cloud, an upstream to remember: a file" "0 write=yes" "$RC $(first)"
assert_grep "… that stays off the branches that go upstream" "不要放進會送到上游的 branch" "$OUT"
run cloud "$W/c" "$(t me/own)" "s#PR_POLICY_OUT=''#PR_POLICY_OUT='never'#"; assert_eq "cloud, someone else's repository: a file" "0 write=yes" "$RC $(first)"
assert_grep "… that stays in the container" "只寫在這個 container 裡，不要 commit" "$OUT"
refute_grep "… and is not to be committed at the old path either" "mv $J" "$OUT"
conf c '{"github_repo":"up/stream"}'
run cloud "$W/c" "$(t me/own)"; assert_eq "cloud, a configuration is in effect and names another target: a file" "0 write=yes" "$RC $(first)"
conf c '{broken'
run cloud "$W/c" "$(t me/own)"; assert_eq "cloud, a configuration that cannot be read: a file" "0 write=yes" "$RC $(first)"
clone c "http://local_proxy@127.0.0.1:41729/git/me/own"
run cloud "$W/c" "$(t me/own)"; assert_eq "cloud, the origin is the git proxy: no file" "0 write=no" "$RC $(first)"
run cloud "$W/c"; assert_eq "cloud, the target was not filled in: it stops" "1|" "$RC|$OUT"
run local "$W/c" "$(t me/own)"; assert_eq "local: the file is written, nothing is said" "0|write=yes" "$RC|$OUT"
# what the text says about the gate is what the gate does
gate() { bash "$PLUGIN/scripts/idd-ci-gate.sh" status --cwd "$W/c" > /dev/null 2>&1; echo $?; }
commit() { git -C "$W/c" add -A && git -C "$W/c" -c user.name=t -c user.email=t@example.test commit -q -m x; }
clone c "https://github.com/me/own.git"; conf c '{"github_repo":"up/stream"}'; commit
assert_eq "a committed $J stops the CI gate" 4 "$(gate)"
git -C "$W/c" mv "$J" "$OLD"; commit
assert_eq "… a committed $OLD does not" 3 "$(gate)"
assert_eq "… and it is read" up/stream "$(bash "$PLUGIN/scripts/find-idd-config.sh" repo --cwd "$W/c" 2>/dev/null)"
# spec-example: cloud-session-runtime / the fields that stop a run from the committed file
plan() { python3 -I "$PLUGIN/scripts/project-test.py" plan --cwd "$W/c" --interaction unattended --runner pytest --without-xdist > /dev/null 2>&1; echo $?; }
lens() { mkdir -p "$W/round"; (cd "$W/c" && python3 -I "$PLUGIN/scripts/verify-round.py" rules --dir "$W/round" --profile prose > /dev/null 2>&1); echo $?; }
assert_eq "… the tests of the project and a verify round run with it" "0 0" "$(plan) $(lens)"
printf '%s\n' '{"github_repo":"up/stream","project_tests":{"test_command":"true"}}' > "$W/c/$OLD"; commit
assert_eq "a committed $OLD with project_tests.test_command: project-test.py refuses" "6 0" "$(plan) $(lens)"
printf '%s\n' '{"github_repo":"up/stream","verify_forbidden":["swift test"]}' > "$W/c/$OLD"; commit
assert_eq "a committed $OLD with verify_forbidden: the verify round stops" "0 2" "$(plan) $(lens)"
printf '%s\n' '{"github_repo":"up/stream","verify_copy":"true"}' > "$W/c/$OLD"; commit
assert_eq "a committed $OLD with verify_copy: the verify round stops" "0 2" "$(plan) $(lens)"
printf '%s\n' "$OLD" >> "$W/c/.gitignore"
assert_eq "git check-ignore names a path git add would leave out" "$OLD" "$(git -C "$W/c" rm -q --cached "$OLD"; git -C "$W/c" check-ignore "$OLD")"

echo "config-cloud: init, the file"
block '"attachments_release": "attachments"$(' || true
for place in local cloud; do
  clone c "https://github.com/me/own.git"; run "$place" "$W/c" "$(t me/own)"
  assert_eq "$place: the file is what it was before #960" '{
  "github_repo": "me/own",
  "github_owner": "me",
  "attachments_release": "attachments"
}' "$(cat "$W/c/$J")"
  run "$place" "$W/c" "$(t up/stream)" "s#TRACKING_UPSTREAM=''#TRACKING_UPSTREAM='me/own'#"
  assert_eq "$place: with an upstream" '{"attachments_release":"attachments","github_owner":"up","github_repo":"up/stream","tracking_upstream":"me/own"}' "$(jq -cS . "$W/c/$J")"
done
clone c ""; run local "$W/c"; assert_eq "the target was not filled in: no file" "1 no" "$RC $([ -e "$W/c/$J" ] && echo yes || echo no)"
# spec-example: cloud-session-runtime / the file for someone else's repository
block '"pr_policy": "never"' || true
for place in local cloud; do
  clone c "https://github.com/else/where.git"; run "$place" "$W/c"
  assert_eq "$place, someone else's repository, run as written: it stops, no file" "1 no" "$RC $([ -e "$W/c/$J" ] && echo yes || echo no)"
  run "$place" "$W/c" "$(t me/own)"
  assert_eq "$place, … with the target filled in: the file" '{
  "github_repo": "me/own",
  "github_owner": "me",
  "attachments_release": "attachments",
  "pr_policy": "never"
}' "$(cat "$W/c/$J")"
done

echo "config-cloud: show and which"
block 'echo "target=' || true
# spec-example: cloud-session-runtime / show and which with an origin at the git proxy
for url in "http://local_proxy@127.0.0.1:41729/git/org/team" "http://localhost:8080/org/team.git" "https://github.com/org/team.git"; do
  clone c "$url"; run cloud "$W/c"; assert_eq "cloud, no configuration, origin $url" "0|config=none
target=org/team
source=origin" "$RC|$OUT"
done
clone c "http://local_proxy@127.0.0.1:41729/git/org/team"; run local "$W/c"
assert_eq "local: such an address names no repository, as before" "0|config=none
target=none
source=none" "$RC|$OUT"
conf c '{"github_repo":"up/stream"}'; run cloud "$W/c"; assert_eq "a configuration wins over the origin" "0|config=$W/c/$J
target=up/stream
source=$W/c/$J" "$RC|$OUT"
# spec-example: cloud-session-runtime / show and which say where the target comes from
conf c '{"pr_policy":"always"}'; run local "$W/c"; assert_eq "a configuration without github_repo: the target is from origin" "0|config=$W/c/$J
target=none
source=none" "$RC|$OUT"
printf -- '---\ngithub_repo: md/old\n---\n' > "$W/c/.claude/issue-driven-dev.local.md"
run local "$W/c"; assert_eq "… and the legacy .md beside it names one" "0|config=$W/c/$J
target=md/old
source=$W/c/.claude/issue-driven-dev.local.md" "$RC|$OUT"
rm -rf "$W/c/.claude/.idd"; run local "$W/c"; assert_eq "only the legacy .md" "0|config=none
target=md/old
source=$W/c/.claude/issue-driven-dev.local.md" "$RC|$OUT"
conf c '{broken'; run cloud "$W/c"; assert_eq "a configuration that cannot be read: it stops with the exit status of the lookup" "3|" "$RC|$OUT"

echo "config-cloud: validate"
block 'cannot reach' || true
clone c "https://github.com/me/own.git"
conf c '{"github_repo":"me/own","tracking_upstream":"far/away","candidates":[{"label":"x","github_repo":"org/team"},{"label":"y"}],"groups":[{"label":"g","repos":[{"github_repo":"me/own","role":"primary"},{"github_repo":"--web/x","role":"tracking"}]}]}'
# spec-example: cloud-session-runtime / validate and a repository that is not attached
run cloud "$W/c"
assert_eq "cloud: the attached ones exist, the other was not checked, and that is no failure" "0|ℹ far/away：這個雲端 session 看不到，沒有檢查
✓ me/own (exists)
✓ org/team (exists)" "$RC|$OUT"
assert_eq "… and no call needed GraphQL" "" "$(calls | grep '^REJECT')"
echo repos/org/team > "$CLOUD_GH/fail"; run cloud "$W/c"; rm -f "$CLOUD_GH/fail"
assert_grep "cloud, an attached repository GitHub answers 404 for: a warning with the reason" "⚠ org/team：gh-rest: repo-view failed: gh: Not Found (HTTP 404)" "$OUT"
run local "$W/c"
assert_eq "local: exists, or a warning, as before" "0|⚠ far/away：GraphQL: Could not resolve to a Repository with the name 'far/away'. (repository)
✓ me/own (exists)
✓ org/team (exists)" "$RC|$OUT"
rm -rf "$W/c/.claude"; run cloud "$W/c"; assert_eq "no configuration: it says so" "1|config=none" "$RC|$OUT"
mkdir -p "$W/c/.claude"; printf -- '---\ngithub_repo: org/team\n---\n' > "$W/c/.claude/issue-driven-dev.local.md"
run cloud "$W/c"; assert_eq "only the legacy .md: its repository is looked up" "0|config=$W/c/.claude/issue-driven-dev.local.md（舊的 .md，只有 github_repo 會被讀）
✓ org/team (exists)" "$RC|$OUT"
printf -- '---\ngithub_repo: --web/x\n---\n' > "$W/c/.claude/issue-driven-dev.local.md"
run cloud "$W/c"; assert_eq "… what is no OWNER/REPO in it does not reach gh" "0||1" "$RC|$(calls)|$(printf '%s\n' "$OUT" | grep -c .)"
printf -- '---\ngithub_repo: org/team\n' > "$W/c/.claude/issue-driven-dev.local.md"
run cloud "$W/c"; assert_eq "… one that cannot be read: exit 3" "3|" "$RC|$OUT"
conf c '{broken'; run cloud "$W/c"; assert_eq "one that cannot be read: exit 3" "3|" "$RC|$OUT"
require "zsh is installed (the blocks are checked under it too)" command -v zsh
if command -v zsh > /dev/null 2>&1; then
  conf c '{"github_repo":"me/own"}'; SH="$(command -v zsh)" run cloud "$W/c"; assert_eq "zsh: validate" "0|✓ me/own (exists)" "$RC|$OUT"
  block 'IS_THIRD_PARTY=false'; SH="$(command -v zsh)" run cloud "$W/c"; assert_eq "zsh: the detection" "0|ORIGIN=me/own IS_FORK=false UPSTREAM= IS_THIRD_PARTY=false" "$RC|$OUT"
fi

echo "config-cloud: the text"
BARE="$(python3 -I - "$SKILL" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
for b in re.findall(r"^```bash\n(.*?)^```", text, re.S | re.M):
    lines = [re.sub(r"(^|\s)#.*$", "", x) for x in b.split("\n")]
    used = [x for x in lines if re.search(r"(^|[^A-Za-z0-9_`'\"-])gh (issue|pr|repo) [a-z]", x) and not re.match(r"\s*(echo|printf)\b", x)]
    if used and "/scripts/lib/cloud-gh.sh" not in b:
        print(used[0].strip()[:100])
PY
)"
assert_eq "every block that calls porcelain sources cloud-gh.sh" "" "$BARE"
assert_output_grep "the note has the closed list of what differs" '封閉列舉，不得依性質相似類推' "$SKILL"

print_summary "config-cloud (#960)"

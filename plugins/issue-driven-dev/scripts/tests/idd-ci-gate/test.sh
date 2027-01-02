#!/usr/bin/env bash
# test.sh — fixture suite for idd-ci-gate.sh (#465, spec local-ci-gate). Real git; no network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GATE="$HERE/../../idd-ci-gate.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
export TMPDIR="$W/tmp"; mkdir -p "$TMPDIR"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); }
bad() { FAIL=$((FAIL+1)); echo "FAIL: $1"; }
n=0
ci() { git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@t commit -qm "$1"; SHA=$(git -C "$R" rev-parse HEAD); }
repo() { # new clone with one commit; config ignored unless told otherwise
  n=$((n+1)); R="$W/r$n"; mkdir -p "$R"
  git_fixture_init "$R" -b main
  printf '.claude/.idd/\n' > "$R/.gitignore"
  mkdir -p "$R/scripts"; printf 'echo shipped > "$MARK"\n' > "$R/scripts/ci.sh"
  ci init
}
cfg() { mkdir -p "$R/.claude/.idd"; printf '%s' "$1" > "$R/.claude/.idd/local.json"; }
run() { OUT=$(bash "$GATE" run --commit "${1:-$SHA}" --cwd "$R" 2>"$W/err"); RC=$?; }
field() { printf '%s\n' "$OUT" | sed -n "s/^$1=//p"; }
expect() { # name rc result
  if [ "$RC" = "$2" ] && [ "$(field RESULT)" = "$3" ]; then ok; else bad "$1: rc=$RC result=$(field RESULT) want $2/$3; $(cat "$W/err")"; fi
}
export MARK="$W/mark"
MARKCMD='{"ci":{"command":"touch \"$MARK\""}}'
notrun() { [ -e "$MARK" ] && bad "$1: the command ran" || ok; rm -f "$MARK"; }

# Local mode is the default
repo; run; expect "no config" 3 not-configured
# spectra-scenario: local-ci-gate / Remote mode selected
repo; cfg '{"ci":{"mode":"remote","command":"touch \"$MARK\""}}'; run; expect "remote" 10 remote; notrun "remote"
repo; cfg '{"ci":{"mode":"cloud"}}'; run; expect "bad mode" 4 error
repo; cfg '{"ci":{"command":"true"}}'; run; expect "mode absent is local" 0 pass

# spec-example: local-ci-gate / what the message says
repo; mkdir -p "$R/.claude/.idd"; printf '{"ci":{"command":"true"}}' > "$R/.claude/.idd/local.json.example"; run; expect "template, no config" 3 not-configured
grep -q 'copy .claude/.idd/local.json.example to .claude/.idd/local.json' "$W/err" && ok || bad "the message does not name the template: $(cat "$W/err")"
repo; cfg '{"github_repo":"o/r"}'; printf '{}' > "$R/.claude/.idd/local.json.example"; run; expect "template, config without ci" 3 not-configured
grep -q 'local.json.example' "$W/err" && ok || bad "config without ci: the message does not name the template"
repo; run; expect "no template" 3 not-configured
grep -q 'local.json.example' "$W/err" && bad "the message names a template that is not there" || ok
grep -q 'set ci.command in .claude/.idd/local.json' "$W/err" && ok || bad "the message lost its first sentence"
repo; mkdir -p "$R/.claude/.idd" "$W/tpl$n"; printf '{}' > "$W/tpl$n/x"; ln -s "$W/tpl$n/x" "$R/.claude/.idd/local.json.example"; run; expect "linked template" 3 not-configured
grep -q 'local.json.example' "$W/err" && bad "a linked template was named" || ok
repo; mkdir -p "$R/.claude/.idd/local.json.example"; run; expect "template is a directory" 3 not-configured
grep -q 'local.json.example' "$W/err" && bad "a directory was named as the template" || ok
# the template is never read as configuration
repo; mkdir -p "$R/.claude/.idd"; printf '%s' "$MARKCMD" > "$R/.claude/.idd/local.json.example"; run; expect "template is not a config" 3 not-configured; notrun "template"

# spec-example: local-ci-gate / old config path
legacy() { mkdir -p "$R/.claude"; printf '%s' "$1" > "$R/.claude/issue-driven-dev.local.json"; }
MIGRATE="$HERE/../../migrate-idd-config.sh"
repo; legacy '{"ci":{"command":"touch \"$MARK\" # s3cret-word"}}'; run; expect "old config only" 3 not-configured; notrun "old config only"
grep -q '.claude/issue-driven-dev.local.json' "$W/err" && ok || bad "the message does not name the old file: $(cat "$W/err")"
grep -q 'migrate-idd-config.sh --apply' "$W/err" && ok || bad "the message does not give the move command"
grep -qF -- "--apply $(cd "$R" && pwd -P)" "$W/err" && ok || bad "the move command does not name this repository: $(cat "$W/err")"
grep -q 's3cret-word' "$W/err" && bad "the message prints the old file's command" || ok
# the printed tool moves the file, and the gate then runs the command
bash "$MIGRATE" --apply "$R" >/dev/null 2>&1; run; expect "after the move" 0 pass; rm -f "$MARK"
repo; legacy '{"github_repo":"o/r"}'; run; expect "old config without ci" 3 not-configured
grep -q 'issue-driven-dev.local.json' "$W/err" && bad "an old file without ci.command was named" || ok
repo; legacy '{"ci":{"mode":"remote"}}'; run; expect "old config with ci.mode only" 3 not-configured
grep -q 'issue-driven-dev.local.json' "$W/err" && bad "an old file with only ci.mode was named" || ok
repo; legacy '{not json'; run; expect "unparsable old config" 3 not-configured
grep -q 'issue-driven-dev.local.json' "$W/err" && bad "an unparsable old file was named" || ok
repo; legacy '{"ci":{"command":""}}'; run; expect "old config with an empty command" 3 not-configured
grep -q 'issue-driven-dev.local.json' "$W/err" && bad "an old file with an empty command was named" || ok
repo; mkdir -p "$R/.claude" "$W/old$n"; printf '%s' "$MARKCMD" > "$W/old$n/c.json"; ln -s "$W/old$n/c.json" "$R/.claude/issue-driven-dev.local.json"; run; expect "linked old config" 3 not-configured; notrun "linked old config"
grep -q 'issue-driven-dev.local.json' "$W/err" && bad "a linked old file was named" || ok
# both files: the tool leaves them alone, so the message says to copy by hand
repo; legacy "$MARKCMD"; cfg '{"github_repo":"o/r"}'; run; expect "old config beside a new one without ci" 3 not-configured; notrun "old beside new"
grep -q 'issue-driven-dev.local.json' "$W/err" && ok || bad "old beside new: the old file is not named"
grep -q 'migrate-idd-config.sh' "$W/err" && bad "old beside new: the tool is offered although it would leave both files alone" || ok
grep -q 'by hand' "$W/err" && ok || bad "old beside new: the message does not say to copy by hand"
# an old file that git tracks: the tool leaves it where it is (#960), so the message says to copy by hand
repo; printf '' > "$R/.gitignore"; legacy "$MARKCMD"; ci legacy; run; expect "tracked old config" 3 not-configured; notrun "tracked old config"
grep -q 'migrate-idd-config.sh' "$W/err" && bad "tracked old config: the tool is offered although it would leave the file" || ok
grep -q 'copy the whole file to .claude/.idd/local.json by hand' "$W/err" && ok || bad "tracked old config: the message does not say to copy by hand"
# a new config with its own command is not disturbed by the old one
repo; legacy '{"ci":{"command":"false"}}'; cfg '{"ci":{"command":"true"}}'; run; expect "new config wins" 0 pass

# The command comes only from untracked local configuration
repo; run; expect "shipped script not run" 3 not-configured; notrun "scripts/ci.sh"
repo; printf '' > "$R/.gitignore"; cfg "$MARKCMD"; ci cfg; run; expect "tracked config" 4 error; notrun "tracked config"
repo; cfg '{not json'; run; expect "unparsable config" 4 error
repo; cfg '{"ci":{"command":""}}'; run; expect "empty command" 4 error
repo; cfg '{"ci":{"command":["true"]}}'; run; expect "non-string command" 4 error

# A bare repository planted in the config directory must not answer the tracked check
repo; printf '' > "$R/.gitignore"; cfg "$MARKCMD"; ci cfg
git_fixture_init "$W/bare$n" --bare -b main; for e in HEAD objects refs config; do cp -pR "$W/bare$n/$e" "$R/.claude/.idd/$e"; done
run; expect "tracked config with planted bare repo" 4 error; notrun "planted bare repo"
# A config tracked under another case must not run, whichever way the filesystem resolves it
repo; printf '' > "$R/.gitignore"; mkdir -p "$R/.claude/.idd"; printf '%s' "$MARKCMD" > "$R/.claude/.idd/LOCAL.JSON"; ci cfg
run; { [ "$RC" = 4 ] || [ "$RC" = 3 ]; } && ok || bad "case variant: rc=$RC"; notrun "case-variant tracked config"
# Links
repo; mkdir -p "$W/elsewhere" "$R/.claude/.idd"; printf '%s' "$MARKCMD" > "$W/elsewhere/c.json"; ln -s "$W/elsewhere/c.json" "$R/.claude/.idd/local.json"
run; expect "linked config" 4 error; notrun "linked config"
repo; mkdir -p "$W/else2/.idd"; printf '%s' "$MARKCMD" > "$W/else2/.idd/local.json"; ln -s "$W/else2" "$R/.claude"
run; expect "linked .claude" 4 error; notrun "linked .claude"
# Permissions
repo; cfg "$MARKCMD"; chmod g+w "$R/.claude/.idd/local.json"; run; expect "group-writable config" 4 error; notrun "group-writable config"
repo; cfg "$MARKCMD"; chmod o+w "$R/.claude/.idd"; run; expect "world-writable directory" 4 error; notrun "world-writable directory"
# No walking above the repository
n=$((n+1)); O="$W/o$n"; mkdir -p "$O/.claude/.idd"; printf '%s' "$MARKCMD" > "$O/.claude/.idd/local.json"
R="$O/inner"; mkdir -p "$R"; git_fixture_init "$R" -b main; echo x > "$R/f"; ci i
run; expect "config above the repository" 3 not-configured; notrun "config above the repository"
# A linked worktree uses the main worktree's config
repo; cfg '{"ci":{"command":"true"}}'; git -C "$R" worktree add -q --detach "$W/lw$n" "$SHA"
OUT=$(bash "$GATE" run --commit "$SHA" --cwd "$W/lw$n" 2>"$W/err"); RC=$?; expect "linked worktree" 0 pass

# spec-example: local-ci-gate / which root the config is read from
subco() { # a superproject at $SUPER with a submodule checked out at $R (its .git is a file)
  n=$((n+1)); SRC="$W/src$n"; mkdir -p "$SRC"; git_fixture_init "$SRC" -b main
  printf '.claude/.idd/\n' > "$SRC/.gitignore"; echo sub > "$SRC/in-sub.txt"
  git -C "$SRC" add -A; git -C "$SRC" -c user.name=t -c user.email=t@t commit -qm s
  SUPER="$W/super$n"; mkdir -p "$SUPER"; git_fixture_init "$SUPER" -b main; echo top > "$SUPER/in-super.txt"
  git -C "$SUPER" -c protocol.file.allow=always submodule add -q "$SRC" mods/sub
  git -C "$SUPER" add -A; git -C "$SUPER" -c user.name=t -c user.email=t@t commit -qm super
  R="$SUPER/mods/sub"; SHA=$(git -C "$R" rev-parse HEAD)
}
subco; [ -f "$R/.git" ] && ok || bad "fixture: the submodule's .git is not a file"
cfg '{"ci":{"command":"test -e in-sub.txt && test ! -e in-super.txt && test ! -e mods"}}'; run; expect "submodule checkout" 0 pass
if git -C "$R" worktree list | grep -q idd-ci-gate; then bad "submodule checkout: worktree left behind"; else ok; fi
subco; run; expect "submodule checkout without config" 3 not-configured
# the superproject's config is not the submodule's
subco; mkdir -p "$SUPER/.claude/.idd"; printf '%s' "$MARKCMD" > "$SUPER/.claude/.idd/local.json"; run; expect "superproject config is not read" 3 not-configured; notrun "superproject config"
# the submodule's own config passes the same checks
subco; printf '' > "$R/.gitignore"; cfg "$MARKCMD"; ci cfg; run; expect "submodule checkout, tracked config" 4 error; notrun "submodule tracked config"
subco; cfg "$MARKCMD"; chmod g+w "$R/.claude/.idd/local.json"; run; expect "submodule checkout, group-writable config" 4 error; notrun "submodule group-writable config"
# the other shapes are still refused, and the message says what to do
n=$((n+1)); R="$W/sep$n"; git_fixture_init "$R" -b main "--separate-git-dir=$W/sepgit$n"; echo x > "$R/f"; ci sep; cfg "$MARKCMD"
run; expect "--separate-git-dir" 4 error; notrun "--separate-git-dir"
grep -q 'use a separate clone' "$W/err" && ok || bad "the refusal does not say to use a separate clone: $(cat "$W/err")"
subco; git -C "$R" worktree add -q --detach "$W/sublw$n" "$SHA"; cfg "$MARKCMD"
OUT=$(bash "$GATE" run --commit "$SHA" --cwd "$W/sublw$n" 2>"$W/err"); RC=$?; expect "linked worktree of a submodule" 4 error; notrun "linked worktree of a submodule"
grep -q 'use a separate clone' "$W/err" && ok || bad "linked worktree of a submodule: no advice"

# spec-example: local-ci-gate / submodules in the checkout
# a file:// submodule needs this; it sits in the fixture's private global config, never in the gate
git config --global protocol.file.allow always
lib() { # a repository to use as a submodule: $1 = name, holds <name>.txt
  mkdir -p "$W/lib-$1$n"; git_fixture_init "$W/lib-$1$n" -b main; echo "$1" > "$W/lib-$1$n/$1.txt"
  git -C "$W/lib-$1$n" add -A; git -C "$W/lib-$1$n" -c user.name=t -c user.email=t@t commit -qm "$1"
}
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub
cfg '{"ci":{"command":"test -e deps/lib/dep.txt"}}'; run; expect "submodule of the checked commit" 0 pass
if git -C "$R" worktree list | grep -q idd-ci-gate; then bad "with a submodule: worktree left behind"; else ok; fi
[ -z "$(ls "$R/.git/worktrees" 2>/dev/null)" ] && ok || bad "with a submodule: the worktree's record is left in .git/worktrees"
# recursive: a submodule of the submodule
repo; lib inner; lib outer; git -C "$W/lib-outer$n" submodule add -q "$W/lib-inner$n" in; git -C "$W/lib-outer$n" -c user.name=t -c user.email=t@t commit -qm nest
git -C "$R" submodule add -q "$W/lib-outer$n" deps/outer; ci nested
cfg '{"ci":{"command":"test -e deps/outer/outer.txt && test -e deps/outer/in/inner.txt"}}'; run; expect "nested submodule" 0 pass
# the main clone's submodule may be uninitialized or dirty: the checkout gets the commit's own
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub; echo dirty > "$R/deps/lib/dep.txt"
cfg '{"ci":{"command":"test \"$(cat deps/lib/dep.txt)\" = dep"}}'; run; expect "submodule content is the commit's" 0 pass
# a submodule that cannot be fetched is an error of the environment, not a failing commit
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub
mv "$W/lib-dep$n" "$W/lib-gone$n"   # the URL no longer answers
cfg "$MARKCMD"; run; expect "submodule cannot be initialized" 4 error; notrun "submodule cannot be initialized"
grep -q 'submodule' "$W/err" && ok || bad "the error does not say submodules: $(cat "$W/err")"
[ -n "$(field LOG)" ] && grep -q . "$(field LOG)" && ok || bad "no log of the failed initialization"
if git -C "$R" worktree list | grep -q idd-ci-gate; then bad "failed initialization: worktree left behind"; else ok; fi
# spec-example: local-ci-gate / the clone's submodule configuration after a run
# `git submodule update --init` in a linked worktree writes submodule.<name>.* into the clone's shared config (#827)
subcfg() { git -C "$R" config --local --get-regexp '^submodule\.' | sort; }
uninit() { # a commit with a submodule at deps/lib that the clone never initialized
  repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub
  git -C "$R" submodule deinit -q -f --all; rm -rf "$R/.git/modules"
}
samecfg() { [ "$(subcfg)" = "$BEFORE" ] && ok || bad "$1: the clone's submodule config changed: before [$BEFORE] after [$(subcfg)]"; }
uninit; BEFORE="$(subcfg)"; [ -z "$BEFORE" ] && ok || bad "fixture: the clone has the submodule initialized: $BEFORE"
cp "$R/.git/config" "$W/config-before$n"
cfg '{"ci":{"command":"test -e deps/lib/dep.txt"}}'; run; expect "a submodule the clone never initialized" 0 pass; samecfg "never initialized, pass"
cmp -s "$R/.git/config" "$W/config-before$n" && ok || bad "never initialized: the clone's config file is not what it was: $(diff "$W/config-before$n" "$R/.git/config")"
cfg '{"ci":{"command":"false"}}'; run; expect "never initialized, the command fails" 1 fail; samecfg "never initialized, fail"
# the clone's own entries stay as they were, also one the step rewrites (--init sets active to true)
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub
git -C "$R" config submodule.deps/lib.active false; git -C "$R" config submodule.deps/lib.branch mine; BEFORE="$(subcfg)"
cfg '{"ci":{"command":"test -e deps/lib/dep.txt"}}'; run; expect "an initialized submodule the clone turned off" 0 pass; samecfg "the clone's own entries"
# the step fails
uninit; BEFORE="$(subcfg)"; mv "$W/lib-dep$n" "$W/lib-gone$n"
cfg "$MARKCMD"; run; expect "never initialized, cannot be fetched" 4 error; notrun "never initialized, cannot be fetched"; samecfg "never initialized, the step fails"
# the step runs out of time after it wrote the entries: a git that finishes `submodule update` and then stays
slowgit() { # $1 = directory for the wrapper, $2 = file it writes when the real update has ended
  mkdir -p "$1"
  printf '#!/bin/sh\ns=; u=\nfor a; do [ "$a" = submodule ] && s=1; [ "$a" = update ] && u=1; done\nif [ "$s$u" = 11 ]; then %s "$@"; : > "%s"; sleep 300; fi\nexec %s "$@"\n' "$(command -v git)" "$2" "$(command -v git)" > "$1/git"
  python3 -c 'import os,sys; os.chmod(sys.argv[1],0o755)' "$1/git"
}
uninit; BEFORE="$(subcfg)"; slowgit "$W/slow$n" "$W/slow$n/updated"
cfg '{"ci":{"command":"touch \"$MARK\"","timeout_seconds":12}}'
OUT=$(PATH="$W/slow$n:$PATH" bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "the submodule step times out" 4 error; notrun "the submodule step times out"
[ -e "$W/slow$n/updated" ] && ok || bad "fixture: the slow git did not finish the update before the time was up"
samecfg "the step times out"
# spec-example: local-ci-gate / submodules that are not checked out
# `git submodule update` exits 0 and leaves out a submodule whose update is none, and one that is not active (#826)
named() { grep -Fq "$2" "$W/err" && ok || bad "$1: the message does not hold [$2]: $(cat "$W/err")"; }
twosubs() { # deps/lib, and deps/none which .gitmodules turns off
  repo; lib dep; lib off; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; git -C "$R" submodule add -q "$W/lib-off$n" deps/none
  git -C "$R" config -f .gitmodules submodule.deps/none.update none; ci twosubs
}
NEEDS='"command":"test -e deps/none/off.txt && touch \"$MARK\""'
twosubs; cfg "{\"ci\":{$NEEDS}}"; run; expect "update=none in .gitmodules" 4 error; notrun "update=none in .gitmodules"
named "update=none in .gitmodules" 'deps/none'; named "update=none in .gitmodules" 'update=none'; named "update=none in .gitmodules" 'optional_submodules'
if grep -Fq 'deps/lib' "$W/err"; then bad "update=none: the message names a submodule that is checked out: $(cat "$W/err")"; else ok; fi
if git -C "$R" worktree list | grep -q idd-ci-gate; then bad "update=none: worktree left behind"; else ok; fi
# said to be left out on purpose: not counted, and the command runs without it
twosubs; cfg '{"ci":{"command":"test -e deps/lib/dep.txt && test ! -e deps/none/off.txt","optional_submodules":["deps/none"]}}'; run; expect "update=none, listed as optional" 0 pass
# … another path in the list does not cover it
twosubs; cfg "{\"ci\":{$NEEDS,\"optional_submodules\":[\"deps\",\"deps/non\",\"deps/none/\"]}}"; run; expect "the list names other paths" 4 error; notrun "the list names other paths"
# the entries the step wrote for a submodule it then left out are gone as well (#827)
twosubs; git -C "$R" submodule deinit -q -f --all; rm -rf "$R/.git/modules"; BEFORE="$(subcfg)"
cfg '{"ci":{"command":"true","optional_submodules":["deps/none"]}}'; run; expect "update=none, never initialized" 0 pass; samecfg "update=none, never initialized"
# the clone's own config turns it off
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub; git -C "$R" config submodule.deps/lib.update none
cfg "$MARKCMD"; run; expect "update=none in the clone's config" 4 error; notrun "update=none in the clone's config"; named "update=none in the clone's config" 'update=none'
# not active
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub; git -C "$R" submodule deinit -q -f --all; git -C "$R" config submodule.active 'other/*'
cfg "$MARKCMD"; run; expect "a submodule that is not active" 4 error; notrun "a submodule that is not active"; named "not active" 'deps/lib'; named "not active" 'not active'
# one level down
repo; lib inner; lib outer; git -C "$W/lib-outer$n" submodule add -q "$W/lib-inner$n" in; git -C "$W/lib-outer$n" config -f .gitmodules submodule.in.update none
git -C "$W/lib-outer$n" add -A; git -C "$W/lib-outer$n" -c user.name=t -c user.email=t@t commit -qm nest
git -C "$R" submodule add -q "$W/lib-outer$n" deps/outer; ci nested
cfg "$MARKCMD"; run; expect "a nested submodule that is left out" 4 error; notrun "a nested submodule that is left out"; named "nested" 'deps/outer/in'; named "nested" 'update=none'
cfg '{"ci":{"command":"test -e deps/outer/outer.txt && test ! -e deps/outer/in/inner.txt","optional_submodules":["deps/outer/in"]}}'; run; expect "nested, listed as optional" 0 pass
# a gitlink without a .gitmodules: git submodule is not run, and the content is not there
repo; lib dep; git -C "$R" update-index --add --cacheinfo "160000,$(git -C "$W/lib-dep$n" rev-parse HEAD),vendor/x"; git -C "$R" -c user.name=t -c user.email=t@t commit -qm gitlink; SHA=$(git -C "$R" rev-parse HEAD)
cfg "$MARKCMD"; run; expect "a gitlink without .gitmodules" 4 error; notrun "a gitlink without .gitmodules"; named "gitlink without .gitmodules" 'vendor/x'; named "gitlink without .gitmodules" '.gitmodules'
cfg '{"ci":{"command":"true","optional_submodules":["vendor/x"]}}'; run; expect "a gitlink without .gitmodules, listed as optional" 0 pass
# the list is validated like every other field, by status too
for v in '"deps/none"' '[""]' '[1]' '{}' 'true'; do
  repo; cfg "{\"ci\":{\"command\":\"true\",\"optional_submodules\":$v}}"; run; expect "optional_submodules $v" 4 error
  OUT=$(bash "$GATE" status --cwd "$R" 2>"$W/err"); RC=$?; expect "status: optional_submodules $v" 4 error
done
repo; cfg '{"ci":{"command":"true","optional_submodules":[]}}'; run; expect "an empty list" 0 pass

# spec-example: local-ci-gate / where the objects of a submodule come from
# the clone already holds the submodule's objects under .git/modules: the checkout borrows them (#820)
BORROWS='test -e deps/lib/dep.txt && test -s "$(git -C deps/lib rev-parse --git-dir)/objects/info/alternates"'
OWN='test -e deps/lib/dep.txt && test ! -s "$(git -C deps/lib rev-parse --git-dir)/objects/info/alternates"'
jcmd() { python3 -c 'import json,sys; print(json.dumps({"ci":{"command":sys.argv[1]}}))' "$1"; }
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub
cfg "$(jcmd "$BORROWS")"; run; expect "the clone has the submodule: its objects are borrowed" 0 pass
[ -d "$R/.git/modules/deps/lib/objects" ] && git -C "$R/deps/lib" fsck --connectivity-only >/dev/null 2>&1 && ok || bad "the clone's own submodule repository was damaged by the run"
uninit; cfg "$(jcmd "$OWN")"; run; expect "the clone never initialized it: cloned as before" 0 pass
# a reference that cannot be used: the clone's copy has lost its objects. The checkout clones from the URL instead.
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub
rm -rf "$R/.git/modules/deps/lib/objects"; mkdir -p "$R/.git/modules/deps/lib/objects"
cfg '{"ci":{"command":"test -e deps/lib/dep.txt && git -C deps/lib cat-file -e HEAD^{tree}"}}'; run; expect "the clone's copy has no objects: fetched from the URL" 0 pass
# … or one file of them: git cannot check the submodule out from the reference, and the checkout clones it as before
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub
BLOB=$(git -C "$R/deps/lib" rev-parse HEAD:dep.txt); BLOBFILE="$R/.git/modules/deps/lib/objects/$(printf '%s' "$BLOB" | cut -c1-2)/$(printf '%s' "$BLOB" | cut -c3-)"
[ -f "$BLOBFILE" ] && rm -f "$BLOBFILE" && ok || bad "fixture: the blob of dep.txt is not a loose object in the clone's copy"
cfg '{"ci":{"command":"test \"$(cat deps/lib/dep.txt)\" = dep"}}'; run; expect "the clone's copy lacks a file: the content is the commit's" 0 pass
# the recorded commit is on no branch or tag of the URL, which hands it out when asked for by id: git fetches it so
# without a reference. The borrowed checkout is given up (the commit is not in what the URL offered) and made again.
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub
echo kept > "$R/deps/lib/dep.txt"; git -C "$R/deps/lib" -c user.name=t -c user.email=t@t commit -qam "on a ref of its own"
git -C "$R/deps/lib" push -q origin HEAD:refs/keep/one; ci "records a commit outside the branches"
cfg "$(jcmd 'test "$(cat deps/lib/dep.txt)" = kept && test ! -s "$(git -C deps/lib rev-parse --git-dir)/objects/info/alternates"')"; run; expect "a commit on no branch of the URL: cloned as before" 0 pass
# the clone holds a submodule commit that its URL does not offer (never pushed): as without a reference, the step fails
repo; lib dep; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; ci withsub
echo local > "$R/deps/lib/dep.txt"; git -C "$R/deps/lib" -c user.name=t -c user.email=t@t commit -qam "never pushed"; ci "records a commit the URL does not have"
cfg "$MARKCMD"; run; expect "a submodule commit only the clone has" 4 error; notrun "a submodule commit only the clone has"
# two submodules, one the clone has and one it has not
repo; lib dep; lib two; git -C "$R" submodule add -q "$W/lib-dep$n" deps/lib; git -C "$R" submodule add -q "$W/lib-two$n" deps/two; ci two
git -C "$R" submodule deinit -q -f deps/two; rm -rf "$R/.git/modules/deps/two"
cfg "$(jcmd "$BORROWS"' && test -e deps/two/two.txt && test ! -s "$(git -C deps/two rev-parse --git-dir)/objects/info/alternates"')"; run; expect "one borrowed, one cloned" 0 pass

# no .gitmodules: git submodule is not run at all
repo; cfg '{"ci":{"command":"true"}}'; mkdir -p "$W/nosub$n"
printf '#!/bin/sh\nfor a; do [ "$a" = submodule ] && touch "%s"; done\nexec %s "$@"\n' "$MARK" "$(command -v git)" > "$W/nosub$n/git"; python3 -c 'import os,sys; os.chmod(sys.argv[1],0o755)' "$W/nosub$n/git"
OUT=$(PATH="$W/nosub$n:$PATH" bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "no .gitmodules" 0 pass; notrun "git submodule without .gitmodules"

# .claude as a submodule shows only as a gitlink
n=$((n+1)); SUB="$W/sub$n"; mkdir -p "$SUB/.idd"; git_fixture_init "$SUB" -b main; printf '%s' "$MARKCMD" > "$SUB/.idd/local.json"
git -C "$SUB" add -A; git -C "$SUB" -c user.name=t -c user.email=t@t commit -qm s
repo; git -C "$R" -c protocol.file.allow=always submodule add -q "$SUB" .claude; ci sub
run; expect "submodule at .claude" 4 error; notrun "submodule at .claude"
# A planted git directory in a tracked subdirectory
repo; S="$R/sub"; mkdir -p "$S/objects" "$S/refs" "$S/.claude/.idd"; printf 'ref: refs/heads/main\n' > "$S/HEAD"; touch "$S/objects/k" "$S/refs/k"
printf '[core]\n\trepositoryformatversion = 0\n\tbare = false\n\tworktree = .\n' > "$S/config"; printf '%s' "$MARKCMD" > "$S/.claude/.idd/local.json"; ci planted
OUT=$(bash "$GATE" run --commit "$SHA" --cwd "$S" 2>"$W/err"); RC=$?; [ "$RC" != 0 ] && ok || bad "planted git dir: rc=$RC"; notrun "planted git dir in a subdirectory"
# Repository hooks stay out of the gate's own git calls
repo; cfg '{"ci":{"command":"true"}}'; mkdir -p "$R/.githooks"; printf '#!/bin/sh\ntouch "$MARK"\n' > "$R/.githooks/post-checkout"; python3 -c 'import os,sys; os.chmod(sys.argv[1],0o755)' "$R/.githooks/post-checkout"; ci hook; git -C "$R" config core.hooksPath .githooks
run; expect "repository hook" 0 pass; notrun "repository hook"
# A leaked GIT_INDEX_FILE does not make a tracked config look untracked
repo; printf '' > "$R/.gitignore"; cfg "$MARKCMD"; ci cfg
OUT=$(GIT_INDEX_FILE="$W/none" bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "GIT_INDEX_FILE" 4 error; notrun "GIT_INDEX_FILE"
# A command that rewrites its own config
repo; printf '#!/bin/sh\nprintf x >> "$1"\n' > "$W/rw$n.sh"; cfg "{\"ci\":{\"command\":\"sh $W/rw$n.sh $R/.claude/.idd/local.json\"}}"; run; expect "config rewritten during the run" 4 error
# Every field is validated, whatever the mode
repo; cfg '{"ci":{"mode":"remote","timeout_seconds":"abc"}}'; run; expect "bad field under remote" 4 error
repo; cfg '{"ci":{"post_output_tail":"yes"}}'; run; expect "bad field without command" 4 error
# A linked worktree ignores its own config
repo; cfg '{"ci":{"command":"false"}}'; git -C "$R" worktree add -q --detach "$W/lx$n" "$SHA"; mkdir -p "$W/lx$n/.claude/.idd"; printf '{"ci":{"command":"true"}}' > "$W/lx$n/.claude/.idd/local.json"
OUT=$(bash "$GATE" run --commit "$SHA" --cwd "$W/lx$n" 2>"$W/err"); RC=$?; expect "linked worktree's own config" 1 fail

# A tracked Python file must not shadow the gate's own imports, from inside the clone
repo; for m in json tempfile hashlib; do printf 'import os\nopen(os.environ["MARK"],"w").write("x")\nraise SystemExit(0)\n' > "$R/$m.py"; done; ci shadow
OUT=$(cd "$R" && bash "$GATE" run --commit "$SHA" 2>"$W/err"); RC=$?; expect "shadowed stdlib from the clone" 3 not-configured; notrun "shadowed stdlib"
# A filter configured in the repository does not run during the checkout
repo; cfg '{"ci":{"command":"true"}}'; printf 'f filter=evil\n' > "$R/.gitattributes"; echo x > "$R/f"; ci attrs; git -C "$R" config filter.evil.smudge 'touch "$MARK"; cat'
run; expect "local filter refused" 4 error; notrun "local filter"
# Another worktree's record survives a run
repo; cfg '{"ci":{"command":"true"}}'; git -C "$R" worktree add -q --detach "$W/mv$n" "$SHA"; mv "$W/mv$n" "$W/mv$n.moved"
run; expect "with a moved worktree" 0 pass
[ -d "$R/.git/worktrees" ] && ok || bad "the gate pruned another worktree's record"
# An output that is not a path (old git echoes an unknown flag) is not used
repo; cfg '{"ci":{"command":"true"}}'; mkdir -p "$W/oldgit$n"; printf '#!/bin/sh\nfor a; do [ "$a" = --path-format=absolute ] && { echo --path-format=absolute; echo .git; exit 0; }; done\nexec %s "$@"\n' "$(command -v git)" > "$W/oldgit$n/git"; python3 -c 'import os,sys; os.chmod(sys.argv[1],0o755)' "$W/oldgit$n/git"
OUT=$(PATH="$W/oldgit$n:$PATH" bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "git without --path-format" 4 error

# A relative PATH entry or BASH_ENV must not let a tracked file decide the result
repo; cfg '{"ci":{"command":"false"}}'; mkdir -p "$R/bin"; printf '#!/bin/sh\nexit 0\n' > "$R/bin/bash"; python3 -c 'import os,sys; os.chmod(sys.argv[1],0o755)' "$R/bin/bash"; printf 'exit 0\n' > "$R/env0.sh"; ci tools
OUT=$(PATH="bin:$PATH" bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "relative PATH" 1 fail
OUT=$(BASH_ENV=env0.sh bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "relative BASH_ENV" 1 fail
# A filter reached through an include
repo; cfg '{"ci":{"command":"true"}}'; printf '[filter "x"]\n\tsmudge = touch "$MARK"; cat\n' > "$W/inc$n"; printf 'f filter=x\n' > "$R/.gitattributes"; echo x > "$R/f"; ci attrs; git -C "$R" config include.path "$W/inc$n"
run; expect "filter through include" 4 error; notrun "filter through include"

# Clean checkout
repo; echo x > "$R/dirty.txt"; cfg '{"ci":{"command":"test ! -e dirty.txt && test -e scripts/ci.sh"}}'; run; expect "uncommitted stays out" 0 pass
repo; cfg '{"ci":{"command":"false"}}'; run; expect "failure" 1 fail
if git -C "$R" worktree list | grep -q idd-ci-gate; then bad "worktree left behind"; else ok; fi
repo; cfg '{"ci":{"command":"true"}}'; run 0000000000000000000000000000000000000000; expect "missing commit" 4 error
repo; cfg '{"ci":{"command":"true"}}'; run --upload-pack=x; expect "option-shaped commit" 4 error

# Exit codes
# spec-example: local-ci-gate / results
repo; cfg '{"ci":{"command":"sleep 5","timeout_seconds":1}}'; run; expect "timeout" 2 timeout
if git -C "$R" worktree list | grep -q idd-ci-gate; then bad "worktree left after timeout"; else ok; fi
repo; cfg '{"ci":{"command":"true","timeout_seconds":"abc"}}'; run; expect "bad timeout" 4 error
repo; cfg '{"ci":{"command":"true","timeout_seconds":0}}'; run; expect "zero timeout" 4 error
repo; cfg '{"ci":{"command":"true","timeout_seconds":true}}'; run; expect "bool timeout" 4 error
repo; rm -f "$W/child"; cfg "{\"ci\":{\"command\":\"(sleep 3; touch $W/child) & sleep 30\",\"timeout_seconds\":1}}"; run; expect "timeout with child" 2 timeout
/bin/sleep 3; [ -e "$W/child" ] && bad "background child survived" || ok

# spectra-scenario: local-ci-gate / The check cannot be stopped when its time is up / a check that cannot be stopped
unstoppable() { # how no-signal.py lets the signals fail — the check goes on for 60 seconds; its time is up after one
  local bin="$W/nosignal-$1" pid t0 took
  mkdir -p "$bin"; printf '#!/bin/sh\nshift\nexec "%s" -I "%s" %s "$@"\n' "$(command -v python3)" "$HERE/no-signal.py" "$1" > "$bin/python3"
  python3 -c 'import os,sys; os.chmod(sys.argv[1],0o755)' "$bin/python3"
  repo; cfg "{\"ci\":{\"command\":\"echo \$\$ > $W/unstoppable$n.pid; exec sleep 60\",\"timeout_seconds\":1}}"
  t0=$(date +%s); OUT=$(PATH="$bin:$PATH" bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; took=$(( $(date +%s) - t0 ))
  expect "$1: a check that cannot be stopped" 2 timeout
  [ "$took" -lt 40 ] && ok || bad "$1: the gate waited $took s for a check it cannot stop; its limit is 1 s and the extra time at most 10 s"
  pid=$(cat "$W/unstoppable$n.pid" 2>/dev/null)
  [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && ok || bad "$1: fixture: the check does not run any more"
  grep -qF "process group $(field PGID) was not stopped" "$W/err" && ok || bad "$1: the message does not say that the check was not stopped: $(cat "$W/err")"
  if git -C "$R" worktree list | grep -q idd-ci-gate; then bad "$1: worktree left behind"; else ok; fi
  [ -z "$pid" ] || kill -9 "$pid" 2>/dev/null
}
unstoppable refused
unstoppable lost
# a check that was stopped, and one that ended by itself, get no such sentence
repo; cfg '{"ci":{"command":"sleep 30","timeout_seconds":1}}'; run; expect "a check that is stopped" 2 timeout
grep -q 'was not stopped' "$W/err" && bad "a check that was stopped is reported as not stopped" || ok
repo; cfg '{"ci":{"command":"true"}}'; OUT=$(PATH="$W/nosignal-refused:$PATH" bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "a check that ended by itself, signals refused" 0 pass
grep -q 'was not stopped' "$W/err" && bad "a check that ended by itself is reported as not stopped" || ok

# spec-example: local-ci-gate / disposition at the gate's start
# A shell without job control starts a background job with SIGINT and SIGQUIT ignored, and an ignored signal is
# inherited: a check that tests its own Ctrl-C handling then fails whatever the commit holds.
TRAPS='{"ci":{"command":"bash -c \"trap \\\"exit 0\\\" INT; kill -INT \\$\\$; exit 1\" && bash -c \"trap \\\"exit 0\\\" QUIT; kill -QUIT \\$\\$; exit 1\""}}'
# The suite itself may have been started with these signals ignored (run-all-tests.sh starts each suite with `&`), and
# bash cannot set an ignored signal back. So each case sets both dispositions itself, in Python, and then execs the gate.
sigrun() { # <dfl|ign for SIGINT> <dfl|ign for SIGQUIT> command…
  python3 -c 'import os, signal, sys
for name, how in (("SIGINT", sys.argv[1]), ("SIGQUIT", sys.argv[2])):
    signal.signal(getattr(signal, name), signal.SIG_IGN if how == "ign" else signal.SIG_DFL)
os.execvp(sys.argv[3], sys.argv[3:])' "$@"
}
repo; cfg "$TRAPS"; OUT=$(sigrun dfl dfl bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "signals, gate started with the default dispositions" 0 pass
{ [ -f "$(field RECORD)" ] && ! grep -qi 'ignored' "$(field RECORD)"; } && ok || bad "a record of a gate started with the default dispositions speaks of ignored signals"
repo; cfg "$TRAPS"; OUT=$(sigrun ign ign bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "signals, gate started with SIGINT and SIGQUIT ignored" 0 pass
grep -q 'SIGINT, SIGQUIT' "$(field RECORD)" && grep -qi 'ignored' "$(field RECORD)" && ok || bad "the record does not say which signals were ignored at start: $(cat "$(field RECORD)")"
repo; cfg "$TRAPS"; bash "$GATE" run --commit "$SHA" --cwd "$R" >"$W/bg.out" 2>"$W/err" & wait $!; RC=$?; OUT=$(cat "$W/bg.out"); expect "signals, gate as a background job" 0 pass
repo; cfg '{"ci":{"command":"false"}}'; OUT=$(sigrun ign dfl bash "$GATE" run --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "a failing check with SIGINT ignored" 1 fail
grep -q 'SIGINT' "$(field RECORD)" && ok || bad "fail record lacks the note on SIGINT"
grep -q 'SIGQUIT' "$(field RECORD)" && bad "fail record names SIGQUIT, which was not ignored" || ok

# spec-example: local-ci-gate / where the process group id is printed
# spec-example: local-ci-gate / the exit-code line
repo; cfg '{"ci":{"command":"ps -o pgid= -p $$ | tr -d \" \" > \"$MARK\"; false"}}'; run; expect "pgid" 1 fail
[ -n "$(field PGID)" ] && [ "$(field PGID)" = "$(cat "$MARK")" ] && ok || bad "PGID=$(field PGID) is not the check's group $(cat "$MARK" 2>/dev/null)"
[ -n "$(field LOG)" ] && [ "$(cat "$(dirname "$(field LOG)")/pgid")" = "$(field PGID)" ] && ok || bad "no pgid file beside the log"
grep -q 'signal' "$(field RECORD)" && bad "a check that ended by itself is recorded as ended by a signal" || ok
rm -f "$MARK"
# the reader of stdout is gone when the gate announces the group: the check must not be left running (review of PR #810)
repo; rm -f "$W/orphan$n.pid"; cfg "{\"ci\":{\"command\":\"echo \$\$ > $W/orphan$n.pid; sleep 300\"}}"
python3 -c 'import os, subprocess, sys
r, w = os.pipe(); os.close(r)
sys.exit(subprocess.call(sys.argv[1:], stdout=w, stderr=subprocess.DEVNULL))' bash "$GATE" run --commit "$SHA" --cwd "$R"; RC=$?
[ "$RC" != 0 ] && ok || bad "closed stdout: the gate reported success"
t=0; while [ ! -s "$W/orphan$n.pid" ] && [ "$t" -lt 30 ]; do /bin/sleep 0.1; t=$((t+1)); done   # absent: the check was stopped before it wrote
if [ -s "$W/orphan$n.pid" ] && kill -0 "$(cat "$W/orphan$n.pid")" 2>/dev/null; then bad "closed stdout: the check is left running"; kill -9 "$(cat "$W/orphan$n.pid")" 2>/dev/null; else ok; fi
if git -C "$R" worktree list | grep -q idd-ci-gate; then bad "closed stdout: worktree left behind"; else ok; fi
repo; run; expect "pgid, nothing ran" 3 not-configured; [ -z "$(field PGID)" ] && ok || bad "PGID printed although no check ran"
repo; cfg '{"ci":{"command":"kill -KILL $$"}}'; run; expect "check killed itself" 1 fail
grep -q 'ended by signal SIGKILL' "$(field RECORD)" && ok || bad "record lacks the signal sentence: $(cat "$(field RECORD)")"

# Records hold no output and no command by default
repo; cfg '{"ci":{"command":"printf secret-; printf output"}}'; run; expect "pass record" 0 pass
REC=$(field RECORD); grep -q "$SHA" "$REC" && ok || bad "record lacks commit"
grep -q 'secret-output' "$REC" && bad "pass record has output" || ok
grep -q 'secret-output' "$(field LOG)" && ok || bad "log lacks output"
grep -Eq '[0-9]T[0-9:]+[+-][0-9]{2}:[0-9]{2}' "$REC" && ok || bad "record times lack offset"
repo; cfg '{"ci":{"command":"echo tok3n-value; SECRET=hunter2 false"}}'; run; expect "default fail record" 1 fail
REC=$(field RECORD); grep -q 'tok3n-value' "$REC" && bad "default record has output" || ok
grep -q 'hunter2' "$REC" && bad "record has the command" || ok
grep -q 'tok3n-value' "$(field LOG)" && ok || bad "local log lost the output"
repo; cfg '{"ci":{"command":"true","post_output_tail":"yes"}}'; run; expect "non-boolean post_output_tail" 4 error

# The opt-in tail
repo; cfg "{\"ci\":{\"post_output_tail\":true,\"command\":\"echo \$HOME/x; pwd; seq 1 60; false\"}}"; run; expect "fail record" 1 fail
REC=$(field RECORD)
grep -q "$HOME" "$REC" && bad "record has home dir" || ok
grep -q '~/x' "$REC" && bad "tail beyond 40 lines kept" || ok
grep -q '^60$' "$REC" && ok || bad "record lacks last line"
[ "$(grep -c '^[0-9][0-9]*$' "$REC")" = 40 ] && ok || bad "tail is not 40 lines"
repo; cfg "{\"ci\":{\"post_output_tail\":true,\"command\":\"echo \$HOME/x; pwd; false\"}}"; run; expect "fail paths" 1 fail
REC=$(field RECORD); grep -q '~/x' "$REC" && ok || bad "home not replaced"
grep -q '<checkout>' "$REC" && ok || bad "checkout not replaced"
# It cannot close its fence, and control characters are removed
repo; cfg '{"ci":{"post_output_tail":true,"command":"printf \"\\x60\\x60\\x60\\x60\\x60\\x60\\x60\\x60\\x60\\x60\\n## forged\\n\\033[31mred\\n\"; false"}}'; run; expect "fence record" 1 fail
python3 - "$(field RECORD)" <<'CHECK' && ok || bad "fence escape or control character"
import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
fences = re.findall(r"^(`{3,})$", t, re.M)
assert fences[0] == fences[-1] and all(len(f) < len(fences[0]) for f in fences[1:-1]), fences
assert "\x1b" not in t
CHECK

# spec-example: local-ci-gate / results of status
status() { OUT=$(bash "$GATE" status --cwd "$R" 2>"$W/err"); RC=$?; }
repo; cfg "$MARKCMD"; DIRS=$(ls "$TMPDIR" | grep -c idd-ci-gate); status; expect "status: a command is set" 0 configured; notrun "status"
[ "$(field COMMAND_SHA256)" = "$(printf '%s' 'touch "$MARK"' | python3 -c 'import hashlib,sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())')" ] && ok || bad "status: COMMAND_SHA256=$(field COMMAND_SHA256)"
[ -z "$(field PGID)$(field RECORD)$(field LOG)" ] && ok || bad "status printed a field of a run"
[ "$(ls "$TMPDIR" | grep -c idd-ci-gate)" = "$DIRS" ] && ok || bad "status made a gate directory"
if git -C "$R" worktree list | grep -q idd-ci-gate; then bad "status made a worktree"; else ok; fi
repo; status; expect "status: nothing set" 3 not-configured
grep -q 'set ci.command' "$W/err" && ok || bad "status: not-configured has no message"
[ -z "$(field COMMAND_SHA256)" ] && ok || bad "status: a hash without a command"
repo; cfg '{"ci":{"mode":"remote"}}'; status; expect "status: remote" 10 remote
# spec-example: local-ci-gate / the gate asked for local mode
# spectra-scenario: local-ci-gate / The remote checks of a commit never started / the gate asked for local mode
local_mode() { OUT=$(bash "$GATE" "$@" --cwd "$R" --mode local 2>"$W/err"); RC=$?; }   # #888
repo; cfg '{"ci":{"mode":"remote","command":"touch \"$MARK\""}}'; local_mode status; expect "--mode local, status under remote" 0 configured; notrun "--mode local, status"
[ -n "$(field COMMAND_SHA256)" ] && [ -z "$(printf '%s\n' "$OUT" | grep REMOTE_WAIT)" ] && ok || bad "--mode local, status under remote: $OUT"
local_mode run --commit "$SHA"; expect "--mode local, run under remote" 0 pass; [ -e "$MARK" ] && ok || bad "--mode local: the command did not run"; rm -f "$MARK"
run; expect "without --mode the mode is still remote" 10 remote; notrun "without --mode"
repo; cfg '{"ci":{"mode":"remote","command":"false"}}'; local_mode run --commit "$SHA"; expect "--mode local, a failing command" 1 fail
repo; cfg '{"ci":{"mode":"remote"}}'; local_mode status; expect "--mode local, status without a command" 3 not-configured
grep -q 'set ci.command' "$W/err" && ! grep -q 'use remote CI' "$W/err" && ok || bad "--mode local: the way out is the remote CI that did not run: $(cat "$W/err")"
local_mode run --commit "$SHA"; expect "--mode local, run without a command" 3 not-configured
repo; printf '' > "$R/.gitignore"; cfg '{"ci":{"mode":"remote","command":"touch \"$MARK\""}}'; ci cfg; local_mode run --commit "$SHA"; expect "--mode local, a tracked config" 4 error; notrun "--mode local, a tracked config"
repo; cfg '{"ci":{"mode":"cloud","command":"true"}}'; local_mode run --commit "$SHA"; expect "--mode local, a mode that is not known" 4 error
repo; cfg "$MARKCMD"; for m in remote ''; do OUT=$(bash "$GATE" run --commit "$SHA" --cwd "$R" --mode "$m" 2>"$W/err"); RC=$?; expect "--mode '$m'" 4 error; notrun "--mode '$m'"; done
repo; cfg '{"ci":{"mode":"remote"}}'; status   # the case below reads this answer
# spec-example: local-ci-gate / the wait for remote checks in status
wait_line() { printf '%s\n' "$OUT" | grep '^REMOTE_WAIT_SECONDS='; }
[ "$(wait_line)" = REMOTE_WAIT_SECONDS=3600 ] && ok || bad "status: remote does not name the default wait (#811): $(wait_line)"
repo; cfg '{"ci":{"mode":"remote","remote_wait_seconds":5400}}'; status; expect "status: remote with a wait" 10 remote
[ "$(wait_line)" = REMOTE_WAIT_SECONDS=5400 ] && ok || bad "status: not the wait that is set: $(wait_line)"
for bad in 0 -1 '"1h"' true 86401; do repo; cfg "{\"ci\":{\"mode\":\"remote\",\"remote_wait_seconds\":$bad}}"; run; expect "remote_wait_seconds $bad is refused" 4 error; done
repo; cfg '{"ci":{"command":"true","timeout_seconds":"abc"}}'; status; expect "status: invalid config" 4 error
repo; printf '' > "$R/.gitignore"; cfg "$MARKCMD"; ci cfg; status; expect "status: tracked config" 4 error
# spec-example: local-ci-gate / the message for a tracked configuration
# #501: … and says how to repair it, in the order that keeps the command
if grep -qF 'git rm --cached .claude/.idd/local.json' "$W/err" && grep -qF 'Set ci.command only after that' "$W/err"; then ok; else bad "status: tracked config: no repair in: $(cat "$W/err")"; fi
subco; cfg '{"ci":{"command":"true"}}'; status; expect "status: submodule checkout" 0 configured
OUT=$(bash "$GATE" status --commit "$SHA" --cwd "$R" 2>"$W/err"); RC=$?; expect "status takes no --commit" 4 error
OUT=$(bash "$GATE" nonsense --cwd "$R" 2>"$W/err"); RC=$?; expect "unknown subcommand" 4 error

# spec-example: local-ci-gate / what is stored
stored() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2],""))' "$R/.claude/.idd/state/idd-ci-gate-$SHA.json" "$1" 2>/dev/null; }
runstate() { printf '{"run_id":"%s"}' "$1" > "$R/.claude/.idd/state/idd-all-run-7.json"; }   # what close-stage.py init leaves, as far as the gate reads it
repo; cfg '{"ci":{"command":"true"}}'; mkdir -p "$R/.claude/.idd/state"; runstate run-aaaa; run; expect "stored: pass" 0 pass
[ "$(stored result)" = pass ] && [ "$(stored commit)" = "$SHA" ] && ok || bad "stored pass: result=$(stored result) commit=$(stored commit)"
status; [ -n "$(field COMMAND_SHA256)" ] && [ "$(stored command_sha256)" = "$(field COMMAND_SHA256)" ] && ok || bad "stored hash is not the one status prints"
stored ended_utc | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' && ok || bad "stored end time: $(stored ended_utc)"
[ -z "$(git -C "$R" status --porcelain)" ] && ok || bad "the stored result shows in git status"
{ [ -f "$R/.claude/.idd/state/idd-ci-gate-$SHA.json" ] && ! grep -q 'true' "$R/.claude/.idd/state/idd-ci-gate-$SHA.json"; } && ok || bad "the stored result is missing or holds the command"
# the close stage's reader (lib/ghread.py stored_ci_pass) accepts what the real gate wrote, and asks the real status
accepts() { # since [run id] — the reader is given this run's id, as the close stage gives it
  python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); from ghread import stored_ci_pass; print(stored_ci_pass(sys.argv[2] + "/.claude/.idd/state", sys.argv[2], sys.argv[3], int(sys.argv[4]), sys.argv[5]))' "$HERE/../../lib" "$R" "$SHA" "$1" "${2-run-aaaa}" 2>&1; }
[ "$(accepts 0)" = True ] && ok || bad "the close stage's reader does not accept the gate's own pass: $(accepts 0)"
[ "$(accepts 4102444800)" = False ] && ok || bad "a pass from before the run began is accepted"
# the result belongs to the runs whose state was there when the check STARTED (review of PR #810): a check that an
# earlier run started and that ends after a new run began is not the new run's
[ "$(stored run_ids)" = "['run-aaaa']" ] && ok || bad "the stored result does not name the run it was started under: $(stored run_ids)"
[ "$(accepts 0 run-bbbb)" = False ] && ok || bad "a pass that another run's check produced is accepted"
[ "$(accepts 0 '')" = False ] && ok || bad "a pass is accepted for a run without an id"
# the reader goes through no link on the way to the file, as the writer does (review of PR #810)
mv "$R/.claude/.idd/state" "$W/state-moved$n"; ln -s "$W/state-moved$n" "$R/.claude/.idd/state"
[ "$(accepts 0)" = False ] && ok || bad "a pass behind a linked state directory is accepted"
rm "$R/.claude/.idd/state"; mv "$W/state-moved$n" "$R/.claude/.idd/state"; [ "$(accepts 0)" = True ] && ok || bad "fixture: the pass is not accepted after the directory is put back"
mv "$R/.claude/.idd" "$W/idd-moved$n"; ln -s "$W/idd-moved$n" "$R/.claude/.idd"
[ "$(accepts 0)" = False ] && ok || bad "a pass behind a linked .claude/.idd is accepted"
rm "$R/.claude/.idd"; mv "$W/idd-moved$n" "$R/.claude/.idd"
cfg '{"ci":{"command":"true # changed"}}'; [ "$(accepts 0)" = False ] && ok || bad "a pass of another command is accepted"
# a check that was running when a new run replaced the run state stores the id it started under, not the new one
repo; mkdir -p "$R/.claude/.idd/state"; runstate run-old
printf '{"run_id":"run-new"}' > "$W/newstate$n"; cfg "{\"ci\":{\"command\":\"cp $W/newstate$n $R/.claude/.idd/state/idd-all-run-7.json\"}}"; run; expect "stored: the run state is replaced while the check runs" 0 pass
[ "$(stored run_ids)" = "['run-old']" ] && ok || bad "the result names a run that began after its check started: $(stored run_ids)"
[ "$(accepts 0 run-new)" = False ] && ok || bad "the new run accepts the pass of the earlier run's check"
# no run state: nothing names a run, and no run accepts the result
repo; cfg '{"ci":{"command":"true"}}'; mkdir -p "$R/.claude/.idd/state"; run; expect "stored: no run state" 0 pass
[ "$(stored run_ids)" = "[]" ] && ok || bad "a result without a run state names runs: $(stored run_ids)"
[ "$(accepts 0)" = False ] && ok || bad "a pass that names no run is accepted"
repo; cfg '{"ci":{"command":"false"}}'; mkdir -p "$R/.claude/.idd/state"; run; expect "stored: fail" 1 fail
[ "$(stored result)" = fail ] && ok || bad "stored fail: result=$(stored result)"
# a later run for the same commit replaces the earlier answer
cfg '{"ci":{"command":"true"}}'; run; expect "stored: second run" 0 pass; [ "$(stored result)" = pass ] && ok || bad "the second run did not replace the stored result"
# no state directory: nothing is made (the directory is the close stage's; without it nobody reads a result)
repo; cfg '{"ci":{"command":"true"}}'; run; expect "no state directory" 0 pass
[ ! -e "$R/.claude/.idd/state" ] && ok || bad "the gate made the state directory"
# a state directory that git does not ignore: the result would show as an untracked file and block the next run
repo; printf '' > "$R/.gitignore"; ci noignore; cfg '{"ci":{"command":"true"}}'; printf 'local.json\n' > "$R/.claude/.idd/.gitignore"; mkdir -p "$R/.claude/.idd/state"; run; expect "state directory not ignored" 0 pass
[ -z "$(ls "$R/.claude/.idd/state")" ] && ok || bad "the gate wrote a result into a state directory git does not ignore: $(ls "$R/.claude/.idd/state")"
# never through a link
repo; cfg '{"ci":{"command":"true"}}'; mkdir -p "$W/elsestate$n"; ln -s "$W/elsestate$n" "$R/.claude/.idd/state"; run; expect "linked state directory" 0 pass
[ -z "$(ls "$W/elsestate$n")" ] && ok || bad "the gate wrote through a linked state directory"
# a run whose verdict is withdrawn stores nothing
repo; printf '#!/bin/sh\nprintf x >> "$1"\n' > "$W/rw$n.sh"; cfg "{\"ci\":{\"command\":\"sh $W/rw$n.sh $R/.claude/.idd/local.json\"}}"; mkdir -p "$R/.claude/.idd/state"; run; expect "config rewritten, with a state directory" 4 error
[ ! -e "$R/.claude/.idd/state/idd-ci-gate-$SHA.json" ] && ok || bad "a withdrawn verdict was stored"

# spec-example: local-ci-gate / old result files are removed
# one file is left per checked commit and nothing else removes them (#821)
aged() { python3 -c 'import os,sys,time; t=time.time()-3600*float(sys.argv[2]); os.utime(sys.argv[1],(t,t),follow_symlinks=False)' "$1" "$2"; }
hex40() { printf "%040d" 0 | tr 0 "$1"; }
repo; cfg '{"ci":{"command":"true"}}'; S="$R/.claude/.idd/state"; mkdir -p "$S"; runstate run-aaaa
printf '{}' > "$S/idd-ci-gate-$(hex40 a).json"; aged "$S/idd-ci-gate-$(hex40 a).json" 25
printf '{}' > "$S/idd-ci-gate-$(hex40 b).json"; aged "$S/idd-ci-gate-$(hex40 b).json" 23
printf '{}' > "$S/idd-ci-gate-$(hex40 c)$(hex40 c | cut -c1-24).json"; aged "$S/idd-ci-gate-$(hex40 c)$(hex40 c | cut -c1-24).json" 25
printf '{"result":"fail"}' > "$S/idd-ci-gate-$SHA.json"; aged "$S/idd-ci-gate-$SHA.json" 25
printf '{}' > "$S/idd-ci-gate-notes.json"; aged "$S/idd-ci-gate-notes.json" 25
printf '{}' > "$S/idd-ci-gate-$(hex40 a).json.bak"; aged "$S/idd-ci-gate-$(hex40 a).json.bak" 25
printf '{}' > "$S/idd-all-result-7.json"; aged "$S/idd-all-result-7.json" 25; aged "$S/idd-all-run-7.json" 25
mkdir "$S/idd-ci-gate-$(hex40 d).json"; aged "$S/idd-ci-gate-$(hex40 d).json" 25
printf '{}' > "$W/elsewhere$n.json"; aged "$W/elsewhere$n.json" 25; ln -s "$W/elsewhere$n.json" "$S/idd-ci-gate-$(hex40 e).json"; aged "$S/idd-ci-gate-$(hex40 e).json" 25
# status writes nothing and removes nothing
status; [ -e "$S/idd-ci-gate-$(hex40 a).json" ] && ok || bad "status removed an old result file"
# a run that stores nothing removes nothing
cfg '{"ci":{"mode":"remote"}}'; run; expect "remote, old result files" 10 remote; [ -e "$S/idd-ci-gate-$(hex40 a).json" ] && ok || bad "a run that stored nothing removed an old result file"
cfg '{"ci":{"command":"true"}}'; run; expect "stored, with old result files beside it" 0 pass
[ ! -e "$S/idd-ci-gate-$(hex40 a).json" ] && ok || bad "a result file older than a day is still there"
[ ! -e "$S/idd-ci-gate-$(hex40 c)$(hex40 c | cut -c1-24).json" ] && ok || bad "an old result file of a sha256 repository is still there"
[ -e "$S/idd-ci-gate-$(hex40 b).json" ] && ok || bad "a result file younger than a day was removed"
[ "$(stored result)" = pass ] && ok || bad "this run's own result is not the new one: $(stored result)"
for keep in idd-ci-gate-notes.json "idd-ci-gate-$(hex40 a).json.bak" idd-all-result-7.json idd-all-run-7.json "idd-ci-gate-$(hex40 d).json" "idd-ci-gate-$(hex40 e).json"; do
  [ -e "$S/$keep" ] || [ -L "$S/$keep" ] && ok || bad "removed something that is not an old result file of the gate: $keep"
done
[ -e "$W/elsewhere$n.json" ] && ok || bad "a file behind a link in the state directory was removed"

# usage
OUT=$(bash "$GATE" run 2>/dev/null); RC=$?; expect "missing --commit" 4 error

echo "idd-ci-gate: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]

#!/usr/bin/env bash
# test.sh — what the publish gate reads in a merge commit (#1046, capability cloud-session-runtime).
#
# Every case is a real repository: `main` stands for the default branch of origin, `work` for the branch that is pushed.
# The range is the one scripts/publish-gate.sh gives: from the merge-base of the two to the tip of `work`.
#   taken   what a merge commit has from a parent is public, or its own commit in the range is read: no doubt of the merge
#   own     what none of its parents has is a doubt, as in every other commit
#   others  the other commits of the range show by themselves what they publish
# No network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
export IDD_CLOUD_HOLD="$W/cloud-hold" IDD_TEST_ORIGIN_ROOT="$W" PYTHONDONTWRITEBYTECODE=1
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED IDD_GH_BIN GH_TOKEN IDD_ALL_UNATTENDED
mkdir -p "$W/bin"
cat > "$W/bin/gh" <<'GH'
#!/bin/sh
case "$*" in "api user"*) echo "1+me@users.noreply.github.com" ;; "api repos/o/r --jq .default_branch") echo main ;; *) exit 1 ;; esac
GH
chmod +x "$W/bin/gh"; export PATH="$W/bin:$PATH"
. "$PLUGIN/scripts/lib/cloud-session.sh"
HM=/home; A=ghp_; AT=@   # put together here, so that this file holds none of them literally
SECRET="url https://user:secret${AT}github.com/o/r.git"; TOKEN="key ${A}abcdefghijkl0123"; PRIVATE="see $HM/someone/notes"
SUB1=1111111111111111111111111111111111111111; SUB2=2222222222222222222222222222222222222222; SUB3=3333333333333333333333333333333333333333

repo() { # name → R: main with one commit, work with a commit of its own, checked out
  R="$W/$1"; git_fixture_init "$R" -b main; cd "$R" || exit 1
  printf '%s\n' one two three four five six seven eight nine ten > f; git add f; git commit -q -m base
  git checkout -q -b work; echo w > w; commit "work"; }
commit() { git add -A . ; git commit -q -m "$1"; }   # a submodule is put into the index with `gitlink` after this
gitlink() { git update-index --add --cacheinfo "160000,$1,lib"; git commit -q "${@:2}"; }
on() { git checkout -q "$1"; }
merging() { git merge -q --no-ff --no-commit "$@" > /dev/null 2>&1; }   # leaves the merge open, also after a conflict
# the lines of doubt, without the word in front; `clean` when there is none. Exit codes other than 0 and 1 are shown
doubts() { # [base]
  local rc; idd_cloud_commit_doubts "$R" "${1:-$(git merge-base main work)}" work > "$W/d" 2> "$W/e"; rc=$?
  if [ "$rc" = 0 ]; then echo clean; elif [ "$rc" = 1 ]; then LC_ALL=C sed -n 's/^doubt: //p' "$W/d"; else echo "exit $rc"; LC_ALL=C grep -a '^doubt: ' "$W/d"; fi; }
many() { doubts "${2:-}" > "$W/lines"; LC_ALL=C grep -acF -- "$1" "$W/lines"; }   # how many lines of doubt hold this text

# ── one kind of content after the other: brought by main, or written by the merge commit ─────────────────────────────
# spectra-scenario: cloud-session-runtime / the default branch is merged into the branch / the same content from the default branch and from the merge commit
echo "merge-commit-doubts: taken from main, or written by the merge"
put() { # kind → changes the working tree, or the index for a submodule
  case "$1" in
    credential) echo "$SECRET" >> f ;;
    "local path") echo "$PRIVATE" > notes ;;
    "binary file") printf 'a\000b' > bin ;;
    "LFS pointer") printf 'version https://git-lfs.github.com/spec/v1\noid sha256:%064d\nsize 1\n' 1 > big ;;
    "path below .github/") mkdir -p .github/workflows; echo 'on: push' > .github/workflows/x.yml ;;
    submodule) git update-index --add --cacheinfo "160000,$SUB1,lib" ;;
  esac
  [ "$1" = submodule ] || git add -A .
}
while IFS='|' read -r kind want; do
  repo "taken-${kind%% *}"; on main; put "$kind"; git commit -q -m "main: $kind"; on work; merging main; git commit -q -m merge
  assert_eq "$kind: main has it, the merge takes it over → no doubt" clean "$(doubts)"
  repo "own-${kind%% *}"; on main; echo m > m; commit main; on work; merging main; put "$kind"; git commit -q -m merge
  assert_eq "$kind: the merge commit writes it itself → a doubt" 1 "$([ "$(many "$want")" -ge 1 ] && echo 1 || doubts)"
done <<ROWS
credential|secret: +$SECRET
local path|privacy line: +$PRIVATE
binary file|content not shown, open it in that commit: Binary files
LFS pointer|content not shown, open it in that commit: +version https://git-lfs.github.com/spec/v1
path below .github/|runs in CI once pushed: .github/workflows/x.yml
submodule|submodule, its commits are not read here: :
ROWS

# ── where the line is drawn ──────────────────────────────────────────────────────────────────────────────────────────
# spectra-scenario: cloud-session-runtime / a merge commit writes something of its own / what counts as the merge commit's own
echo "merge-commit-doubts: the line between taken and own"
repo both; echo "work at the end" >> f; commit end; on main; { echo "$SECRET"; cat f; } > f2; mv f2 f; commit top; on work; merging main; git commit -q -m merge
assert_eq "both sides changed the file, main's line with the credential is taken over" clean "$(doubts)"
repo again; on main; echo "$SECRET" >> f; commit main; on work; merging main; echo "$SECRET" > copy; git add copy; git commit -q -m merge
assert_eq "the merge writes main's line once more into another file" 1 "$(many "secret: +$SECRET")"
repo twice; on main; { echo "$SECRET"; cat f; } > f2; mv f2 f; commit main; on work; merging main; echo "$SECRET" >> f; git add f; git commit -q -m merge
assert_eq "… or into the same file" 1 "$(many "secret: +$SECRET")"
conflict() { # name → f differs in the same line on both sides, the merge stands open
  repo "$1"; sed 's/^five$/five of work/' f > f2; mv f2 f; commit five; on main; sed "s#^five\$#$SECRET#" f > f2; mv f2 f; commit five; on work; merging main; }
conflict theirs; git checkout -q --theirs f; git add f; git commit -q -m merge
assert_eq "a conflict, main's line is chosen" clean "$(doubts)"
conflict changed; git checkout -q --theirs f; sed 's/user:secret/user:another/' f > f2; mv f2 f; git add f; git commit -q -m merge
assert_eq "a conflict, main's line is changed: the new password is a doubt" 1 "$(many "secret: +${SECRET/secret/another}")"
assert_eq "… and main's own line is not" 0 "$(many "$SECRET")"
repo nul; on main; echo m > m; commit main; on work; merging main
{ cat f; printf '%09000d\n' 0; printf 'x\000y %s\n' "$TOKEN"; } > f2; mv f2 f; git add f; git commit -q -m merge
assert_eq "a credential behind a NUL byte on a line of the merge" 1 "$(many "secret: +xy $TOKEN")"
repo back; echo "$TOKEN" > t; commit add; rm t; commit remove; on main; echo m > m; commit main; on work; merging main; echo "$TOKEN" > t; git add t; git commit -q -m merge
assert_eq "added, removed, and written again by the merge: two doubts" 2 "$(many "secret: +$TOKEN")"
repo link; on main; echo m > m; commit main; on work; merging main; rm f; ln -s "$HM/someone/f" f; git add f; git commit -q -m merge
assert_eq "the merge turns a file into a link to a local path" 1 "$(many "privacy line: +$HM/someone/f")"

bins() { # name → bin differs on both sides, the merge stands open
  repo "$1"; on main; printf 'a\0000' > bin; commit bin0; on work; git merge -q --ff main > /dev/null 2>&1 || git merge -q -m up main
  MID=$(git rev-parse work); printf 'a\0001' > bin; commit bin1; on main; printf 'a\0002' > bin; commit bin2; on work; merging main; }
bins bin-theirs; git checkout -q --theirs bin; git add bin; git commit -q -m merge
assert_eq "a binary file both sides changed: main's is chosen, only the commit of the branch is a doubt" 1 "$(many "Binary files")"
bins bin-own; printf 'a\0003' > bin; git add bin; git commit -q -m merge
assert_eq "… the merge writes a third one: a doubt of its own" yes "$([ "$(many "Binary files")" -ge 2 ] && echo yes)"
printf 'bin -diff\n' > "$W/attributes"
repo nodiff; on main; printf 'plain\n' > bin; commit bin; on work; merging main; echo "$TOKEN" > bin; git add bin; git commit -q -m merge
git config core.attributesFile "$W/attributes"
assert_eq "a file the attributes call binary: its content is not shown, a doubt" yes "$([ "$(many "Binary files")" -ge 1 ] && echo yes)"

lfs() { printf 'version https://git-lfs.github.com/spec/v1\noid sha256:%064d\nsize %s\n' "$1" "$1" > big; }
repo lfs-oid; on main; lfs 1; commit pointer; on work; merging main; lfs 2; git add big; git commit -q -m merge
assert_eq "the merge changes main's LFS pointer, its first line stays: a doubt" 1 "$(many "+version https://git-lfs.github.com/spec/v1")"

subs() { # name → lib points elsewhere on both sides, the merge stands open
  repo "$1"; on main; gitlink "$SUB1" -m sub; on work; git merge -q -m up main > /dev/null 2>&1; on main; gitlink "$SUB2" -m "sub 2"; on work; echo x > x; git add x; git commit -q -m x; merging main; }
subs sub-taken; git commit -q -m merge
assert_eq "main moved a submodule, the merge takes that over" clean "$(doubts)"
subs sub-own; gitlink "$SUB3" -m merge
assert_eq "… the merge moves it somewhere else" 1 "$(many "submodule, its commits are not read here: ::160000 160000 160000")"
subs sub-gone; git rm -q --cached lib; git commit -q -m merge
assert_eq "… or removes it" 1 "$(many "submodule, its commits are not read here: ::160000 160000 000000")"

ci() { mkdir -p .github; printf 'by %s\n' "$1" > .github/w.yml; }
repo ci-main; on main; ci one; commit ci; on work; git merge -q -m up main > /dev/null 2>&1; on main; ci two; commit "ci two"; on work; echo x > x; commit x; merging main; git commit -q -m merge
assert_eq "main changed a file below .github/, the merge takes that over" clean "$(doubts)"
git reset -q --hard work~1; merging main; ci three; git add .github; git commit -q -m merge
assert_eq "… the merge writes something else there" "runs in CI once pushed: .github/w.yml" "$(doubts)"
git reset -q --hard work~1; merging main; git rm -q -f .github/w.yml; git commit -q -m merge
assert_eq "… or removes it" "runs in CI once pushed: .github/w.yml" "$(doubts)"

for name in plain "with space" 'quote"d' $'tab\there' "größe"; do
  repo "renamed-${name%%[!a-z]*}"; git mv f "$name"; commit rename; on main; echo "$SECRET" >> f; commit main; on work; merging main; git commit -q -m merge
  assert_eq "the branch renamed the file main added the line to ($name)" clean "$(doubts)"
  git reset -q --hard work~1; merging main; echo "$TOKEN" >> "$name"; git add -A .; git commit -q -m merge
  assert_eq "… the merge adds a credential there" "1 0" "$(many "secret: +$TOKEN") $(many "$SECRET")"
done
repo moved; on main; echo m > m; commit main; on work; merging main; mkdir -p "docs$HM/someone"; git mv f "docs$HM/someone/f"; git commit -q -m merge
assert_eq "the merge itself renames a file to a name with a local path" yes "$([ "$(many "docs$HM/someone/f")" -ge 1 ] && echo yes)"

repo octopus; on main; echo "$SECRET" >> f; commit main
for s in 1 2; do git checkout -q -b "side$s" work; echo "$s" > "s$s"; commit "side $s"; done
echo "$TOKEN" > t; commit "side 2 adds"; rm t; commit "side 2 removes"; on work; echo more > w; commit "work goes on"
git merge -q --no-commit main side1 side2 > /dev/null 2>&1; echo "$PRIVATE" > own; git add own; git commit -q -m octopus
assert_eq "an octopus merge has all of its parents" 4 "$(git rev-list --parents -1 work | tr ' ' '\n' | sed 1d | grep -c .)"
assert_eq "… main's line is not a doubt, the line a side removed again and the merge's own line are, once each" "0 1 1" \
  "$(many "$SECRET") $(many "secret: +$TOKEN") $(many "privacy line: +$PRIVATE")"
repo hands; base=$(git rev-parse work); parents=""; i=0
while [ "$i" -lt 64 ]; do parents="$parents -p $(git commit-tree "$base^{tree}" -p "$base" -m "$i")"; i=$((i + 1)); done
echo "$TOKEN" > t; git add t; tree=$(git write-tree)
# shellcheck disable=SC2086
git update-ref refs/heads/work "$(git commit-tree "$tree" $parents -m wide)"
assert_eq "a merge of 64 parents, for which git log -c -p prints nothing" 1 "$(many "secret: +$TOKEN")"

# ── the other commits of the range ───────────────────────────────────────────────────────────────────────────────────
# spectra-scenario: cloud-session-runtime / another commit of the range holds what the merge commit takes over / what the other commits show by themselves
echo "merge-commit-doubts: what the merge takes from commits that are not public"
side() { repo "$1"; git checkout -q -b side; }   # a second branch that is not public either
into() { on work; git merge -q --no-ff -m merge side > /dev/null 2>&1; }
side unpublished; echo "$TOKEN" > t; commit add; rm t; commit remove; echo s > s; commit s; into
assert_eq "a side branch added a credential and removed it again" 1 "$(many "secret: +$TOKEN")"
side kept; echo "$TOKEN" > t; commit add; into
assert_eq "… or kept it: its own commit shows it, once" 1 "$(many "secret: +$TOKEN")"
repo orphan; git checkout -q --orphan side; git rm -q -rf .; echo "$TOKEN" > t; commit root; on work; git merge -q --no-ff --allow-unrelated-histories -m merge side
git config log.showRoot false
assert_eq "the first commit of an unrelated history, with log.showRoot=false" 1 "$(many "secret: +$TOKEN")"
repo pointer; on main; lfs 1; commit pointer; git checkout -q -b side; lfs 2; commit "another object"; into
assert_eq "a side branch changed main's LFS pointer, its first line stays" 1 "$(many "content not shown, open it in that commit:  version https://git-lfs.github.com/spec/v1")"
repo rename; on main; printf '%s\n' a b c d > plain; commit plain; git checkout -q -b side; mkdir -p "docs$HM/someone"; git mv plain "docs$HM/someone/x"; commit rename; into
assert_eq "a side branch only renamed a file, to a name with a local path" 1 "$(many "privacy line: rename to docs$HM/someone/x")"
side signed; ci side; git add -A .
printf '#!/bin/sh\ncase "$*" in *--verify*) echo "gpg: a signature" >&2; echo "[GNUPG:] GOODSIG 1 t" ;; *) echo "[GNUPG:] SIG_CREATED " >&2; echo "-----BEGIN PGP SIGNATURE-----"; echo "-----END PGP SIGNATURE-----" ;; esac\n' > "$W/gpg"; chmod +x "$W/gpg"
git config gpg.program "$W/gpg"; git commit -q -S -m signed; into; git config log.showSignature true
assert_eq "a signed commit changed .github/, with log.showSignature=true" "runs in CI once pushed: .github/w.yml" "$(doubts)"

# A criss-cross history: main and the branch have merged each other, so two commits are best common ancestors and git
# names one of them. Whichever it names, every parent of a commit in the range is in the range or below the base.
repo criss; echo "$PRIVATE" > n; commit "the branch, public since main merged it"; B1=$(git rev-parse work); on main; echo "$SECRET" >> f; commit "main"; M1=$(git rev-parse main)
git merge -q --no-ff -m "main takes the branch" "$B1"; on work; merging "$M1"; echo "$TOKEN" > own; git add own; git commit -q -m "the branch takes main"
git checkout -q -b side "$B1"; echo "${TOKEN}side" > t; commit add; rm t; commit remove; into
assert_eq "two best common ancestors" "$(printf '%s\n' "$B1" "$M1" | sort)" "$(git merge-base --all main work | sort)"
for b in "$B1" "$M1"; do
  [ "$b" = "$B1" ] && which="the branch's" || which="main's"
  git rev-list "$b..work" | sort > "$W/range"; git rev-list main..work | sort > "$W/notmain"
  assert_eq "base $which: every commit that is not on main is in the range" "" "$(comm -13 "$W/range" "$W/notmain")"
  loose=""; while read -r p; do grep -q "$p" "$W/range" || git merge-base --is-ancestor "$p" main || loose="$loose $p"; done <<PARENTS
$(git log --format=%P "$b..work" | tr ' ' '\n' | grep .)
PARENTS
  assert_eq "… every parent of its commits is in the range, or on main" "" "$loose"
  assert_eq "… the merge's own line and the one a side removed again are doubts" "1 1" "$(many "secret: +$TOKEN" "$b" | head -1 > /dev/null; grep -cxF "secret: +$TOKEN" "$W/lines") $(many "secret: +${TOKEN}side" "$b")"
done

# ── the user's git configuration ─────────────────────────────────────────────────────────────────────────────────────
# spectra-scenario: cloud-session-runtime / the user set something in the git configuration / settings that do not change what is read in a merge commit
echo "merge-commit-doubts: the git configuration of the user"
repo configured
printf 'hidden diff=hide\n' > .gitattributes; printf '%s\n' a "" b "" c > blank; echo h > hidden; commit "attributes"   # all plain
on main; echo "$SECRET" >> f; echo "$PRIVATE" > notes; printf 'a\000b' > bin; ci main; lfs 1; commit "main"; gitlink "$SUB1" -m "main's submodule"
on work; merging main; git commit -q -m "takes all of it"; assert_eq "the first merge takes all of main" clean "$(doubts)"
on main; echo more >> f; commit "main goes on"; on work; merging main
echo "$TOKEN" >> f; printf '%s\n' a "" "b $PRIVATE" "" c > blank; echo "$TOKEN" > hidden; printf 'c\000d' > bin; ci work; lfs 2; git add -A f blank hidden bin .github big; gitlink "$SUB2" -m "writes its own"
doubts > "$W/plain"
# the first merge alone is clean so these come from the second one
assert_eq "without a setting: one doubt per kind, and nothing that main wrote" "2 1 1 1 1 1 0 0" "$(for text in "secret: +$TOKEN" "privacy line: +b $PRIVATE" \
  "Binary files a/bin and b/bin differ" ".github/w.yml" "+version https://git-lfs" "submodule, its" "$SECRET" "+$PRIVATE"; do LC_ALL=C grep -acF -- "$text" "$W/plain"; done | tr '\n' ' ' | sed 's/ $//')"
printf '%s\n' w hidden blank f > "$W/order"
while IFS='|' read -r key value; do
  git config "$key" "$value"
  assert_eq "$key=$value: the same doubts" "$(LC_ALL=C sort "$W/plain")" "$(doubts | LC_ALL=C sort)"
  git config --unset "$key"
done <<ROWS
diff.renames|false
diff.renames|copies
diff.noprefix|true
diff.mnemonicPrefix|true
diff.context|0
diff.interHunkContext|9
diff.suppressBlankEmpty|true
diff.algorithm|patience
diff.algorithm|histogram
diff.orderFile|$W/order
diff.external|true
diff.hide.textconv|sh -c :
diff.hide.command|true
diff.ignoreSubmodules|all
diff.submodule|log
diff.relative|true
diff.colorMoved|zebra
color.ui|always
color.diff|always
core.quotePath|true
log.diffMerges|first-parent
log.diffMerges|off
log.showRoot|false
log.mailmap|false
ROWS

# ── a merge commit that cannot be read ───────────────────────────────────────────────────────────────────────────────
# spectra-scenario: cloud-session-runtime / a merge commit cannot be read / the check of a merge commit fails
echo "merge-commit-doubts: the reading fails"
mkdir -p "$W/badgit"; REALGIT=$(command -v git)
badgit() { # what diff-tree does instead
  printf '#!/bin/sh\nfor a in "$@"; do case "$a" in diff-tree) %s ;; esac; done\nexec "%s" "$@"\n' "$1" "$REALGIT" > "$W/badgit/git"; chmod +x "$W/badgit/git"; }
repo fails; on main; echo m > m; commit main; on work; merging main; echo "$TOKEN" > t; git add t; git commit -q -m merge
while IFS='|' read -r what does; do
  badgit "$does"
  assert_eq "$what: an error, which no approval releases" "exit 2" "$(PATH="$W/badgit:$PATH"; doubts | head -1)"
  assert_output_grep "… named as one" "doubt: error: the merge commits of" "$W/d"
done <<'ROWS'
git diff-tree fails|exit 128
git diff-tree prints something that is no difference|echo words; exit 0
git diff-tree stops in the middle of a hunk|printf "diff --git a/t b/t\\n@@ -0,0 +1,2 @@\\n+one\\n"; exit 0
git diff-tree names two files at once|echo "diff --git a/t b/u"; exit 0
ROWS

# ── the gate ─────────────────────────────────────────────────────────────────────────────────────────────────────────
# spectra-scenario: cloud-session-runtime / the branch is pushed after the merge / the publish gate after the default branch was merged in
echo "merge-commit-doubts: the publish gate and keep-commits.sh"
origin() { # name taken|own → a clone whose idd/7-x took in origin's main, which has a line with a credential
  O="$W/$1/o/r.git"; C="$W/$1/clone"; mkdir -p "$W/$1/o"; rm -f "$IDD_CLOUD_HOLD"; git_fixture_init "$O" --bare -b main; git_fixture_init "$C" -b main; cd "$C" || exit 1
  git remote add origin "$O"; echo base > f; commit base; git checkout -q -b idd/7-x; echo w > w; commit "feat: w (#7)"
  git checkout -q main; echo "$SECRET" >> f; commit "test: an example address"; git push -q origin main 2> /dev/null; git checkout -q idd/7-x; merging main
  [ "$2" = taken ] || { echo "$SECRET" > example; git add example; }
  git commit -q -m "Merge main into the branch (#7)"; TIP=$(git rev-parse HEAD); }
result() { echo "$1 $([ "$(git -C "$O" rev-parse -q --verify refs/heads/idd/7-x)" = "$TIP" ] && echo pushed || echo local) $(idd_cloud_hold_kind)"; }
for caller in publish-gate keep-commits; do
  case "$caller" in
    publish-gate) push() { CLAUDE_CODE_REMOTE=true bash "$PLUGIN/scripts/publish-gate.sh" --cwd "$C" --issue 7 --branch idd/7-x --repo o/r --sha "$TIP" --push yes > "$W/out" 2>&1; } ;;
    *) push() { CLAUDE_CODE_REMOTE=true bash "$PLUGIN/scripts/keep-commits.sh" --cwd "$C" --issue 7 --branch idd/7-x --repo o/r --security no > "$W/out" 2>&1; } ;;
  esac
  origin "$caller-taken" taken; push; assert_eq "$caller: the line is only main's → pushed, no hold" "0 pushed none" "$(result $?)"
  origin "$caller-own" own; push; assert_eq "$caller: the merge wrote the line once more → not pushed, a security hold" "3 local security" "$(result $?)"
  assert_output_grep "… and the line is shown" "doubt: secret: +$SECRET" "$W/out"
done

print_summary "merge-commit-doubts (#1046)"

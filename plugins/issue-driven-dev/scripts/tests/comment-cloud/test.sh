#!/usr/bin/env bash
# comment-cloud — /idd-comment and /idd-edit in a Claude Code cloud session (#958, capability cloud-session-runtime).
#
#   prep      scripts/cloud-post-prep.sh: the hold, the repository, the packages, the privacy level
#   comment   the bash blocks of skills/idd-comment/SKILL.md as written, with their placeholders filled in
#   edit      the step blocks of skills/idd-edit/SKILL.md: four modes, the hold, restore, nobody there
#   reopen    the reopen of /idd-close: the comment is posted by /idd-comment, and idd-update's block runs after it
#   local     outside a cloud session nothing of this is asked
#
# GitHub is the stand-in of the cloud-session suite: it answers REST and refuses porcelain, GraphQL, search and the paths
# the session's proxy refuses; a refused call is a line REJECT in calls.log. The gates are the real gh-egress.sh, which
# needs the packages of requirements-egress.txt. A stand-in python3 loads the parser only after its stand-in pip ran.
# As in a real run, ${CLAUDE_PLUGIN_ROOT} is replaced in the text of a block and is NOT in its environment (#401). No network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
COMMENT="$PLUGIN/skills/idd-comment/SKILL.md"; EDIT="$PLUGIN/skills/idd-edit/SKILL.md"; CLOSE="$PLUGIN/skills/idd-close/SKILL.md"
HELPER="$PLUGIN/scripts/idd-edit-helper.py"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
trap 'chmod -R u+rwx "$W" 2>/dev/null; git_fixture_cleanup' EXIT   # an archive entry has mode 0000
export TMPDIR="$W/"   # the runs and backups of idd-edit-helper.py stay in the sandbox; with a slash at the end, as on macOS
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
export IDD_CLAUDE_JSON=/nonexistent PYTHONDONTWRITEBYTECODE=1 IDD_CLOUD_HOLD="$W/cloud-hold"
unset CLAUDE_PLUGIN_ROOT IDD_GH_BIN GH_TOKEN GH_REPO GH_HOST CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED IDD_EDIT_HELPER_TEST_MODE
mkdir -p "$W/bin" "$W/gh" "$W/py" "$W/py2"
export CLOUD_GH="$W/gh"
printf '#!/usr/bin/env bash\nexec python3 "%s" "$@"\n' "$HERE/../cloud-session/fake-gh.py" > "$W/bin/gh"; chmod +x "$W/bin/gh"
calls() { cat "$CLOUD_GH/calls.log" 2>/dev/null; }
writes() { calls | grep -cE ' (PATCH|POST)( |$)'; }
rejected() { calls | grep '^REJECT'; }
hold() { if [ "$1" = none ]; then rm -f "$IDD_CLOUD_HOLD"; else printf 'kind=%s\nreason=r1\n' "$1" > "$IDD_CLOUD_HOLD"; fi; }

# The first python3 of the session's PATH ($SPATH; the suite itself keeps its own): nothing loads the parser until its pip ran; everything else is the real one.
REAL_PY="$(command -v python3)"
cat > "$W/py/python3" <<PY
#!/bin/bash
case " \$* " in
  *mention_scan_text.py*) [ -e "$W/installed" ] || { echo "ModuleNotFoundError: markdown_it" >&2; exit 1; } ;;
  *" -m pip "*) echo "\$PWD|\${PYTHONPATH:-}|\$*" >> "$W/pip.log"
                [ "\${PIP_MODE:-ok}" = ok ] || { echo "ERROR: no matching distribution" >&2; exit 1; }
                : > "$W/installed"; exit 0 ;;
esac
exec "$REAL_PY" "\$@"
PY
chmod +x "$W/py/python3"
SYS="$W/sys"; mkdir -p "$SYS"   # the tools, and no other python3 that would load the parser
for t in bash git jq grep sed tr cut tail head cat env dirname basename mktemp rm cp cmp sort paste awk wc date find ls mkdir chmod touch mv shasum stat; do
  ln -s "$(command -v "$t")" "$SYS/$t"; done
SPATH="$W/bin:$W/py:$SYS"

REPO_DIR="$W/clone"; git_fixture_init "$REPO_DIR" -b main; git -C "$REPO_DIR" commit -q --allow-empty -m base

state() { # [private: true|false] [push: true|false] — a new GitHub: #7 and three comments of it, one by someone else
  : > "$CLOUD_GH/calls.log"; rm -f "$CLOUD_GH/fail"
  python3 -I - "$CLOUD_GH/state.json" "${1:-false}" "${2:-true}" <<'PY'
import json, sys
path, private, push = sys.argv[1], sys.argv[2] == "true", sys.argv[3] == "true"
def note(n, body, who="me", assoc="OWNER"):
    return {"id": n, "node_id": f"IC_{n}", "issue_url": "https://api.github.com/repos/o/r/issues/7", "user": {"login": who, "type": "User"},
            "html_url": f"https://github.com/o/r/issues/7#issuecomment-{n}", "author_association": assoc, "minimized": None,
            "created_at": f"2026-01-0{n}T00:00:00Z", "updated_at": f"2026-01-0{n}T00:00:00Z", "body": body}
json.dump({"repo": {"id": 1, "full_name": "o/r", "name": "r", "owner": {"login": "o"}, "default_branch": "main", "fork": False, "private": private,
                    "html_url": "https://github.com/o/r", "permissions": {"admin": push, "push": push, "pull": True}},
           "assignees": ["me", "real-login"],
           "issues": {"7": {"number": 7, "title": "Crash", "state": "closed", "labels": [], "assignees": [], "milestone": None, "user": {"login": "me"},
                            "body": "## Problem\n\nIt crashes.\n\n## Expected\n\nthe wrong thing\n\n---\n\n## Current Status\n\n**Phase**: closed\n",
                            "repository_url": "https://api.github.com/repos/o/r", "html_url": "https://github.com/o/r/issues/7",
                            "author_association": "OWNER", "created_at": "2026-01-01T00:00:00Z"}},
           "comments": {"7": [note(1, "## Note\n\nthe first wrong text\n"), note(2, "words of someone else\n", "stranger", "NONE"),
                              note(3, "## Note\n\nwrite to a.person@corp.test\n")]},
           "pulls": []}, open(path, "w"))
PY
}
st() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); C=d["comments"]["7"]; I=d["issues"]["7"]; print(eval(sys.argv[2]))' "$CLOUD_GH/state.json" "$1"; }
body_of() { st "next(c['body'] for c in C if c['id'] == $1)"; }

fill() { # <skill> <a line the block holds> <PLACEHOLDER=>value>… → $W/block.sh, the block with the values filled in
  PLUGIN_AS_TEXT="$PLUGIN" python3 -I - "$@" > "$W/block.sh" <<'PY'
import os, re, sys
text = open(sys.argv[1], encoding="utf-8").read().replace("${CLAUDE_PLUGIN_ROOT}", os.environ["PLUGIN_AS_TEXT"])
hits = [b for b in re.findall(r"^```bash\n(.*?)^```", text, re.S | re.M) if sys.argv[2] in b]
if len(hits) != 1:
    sys.exit(f"{len(hits)} blocks hold {sys.argv[2]!r}")
for pair in sys.argv[3:]:
    key, _, value = pair.partition("=>")
    if key not in hits[0]:
        sys.exit(f"no {key!r} in the block")
    hits[0] = hits[0].replace(key, value)
print(hits[0])
PY
}
run() { # [command…, else the block] → OUT (both streams), RC, as one Bash call of the session
  [ $# -gt 0 ] || set -- bash "$W/block.sh"
  OUT="$(cd "$REPO_DIR" && PATH="$SPATH" CLAUDE_CODE_REMOTE="${REMOTE-true}" CLAUDE_CODE_SESSION_ATTENDED="${WHO-1}" "$@" 2>&1)"; RC=$?; }
val() { printf '%s\n' "$OUT" | sed -n "s/^$1=//p" | head -1; }
fresh() { rm -f "$W/installed" "$W/pip.log"; }

# ── the preparation ─────────────────────────────────────────────────────────
echo "comment-cloud: scripts/cloud-post-prep.sh"
PREP="$PLUGIN/scripts/cloud-post-prep.sh"
prep() { run bash "$PREP" --repo "${1:-o/r}" --for "${2:-idd-comment}"; }
# spectra-scenario: cloud-session-runtime / a person comments and corrects in a new cloud session / a cloud session is made ready for a comment or an edit
fresh; state; prep
assert_eq "attended, the packages are missing: ready, and the level of an own public repository" "0 SCRUB=warn" "$RC $(printf '%s\n' "$OUT" | tail -1)"
assert_eq "… pip ran once, from / and with the pinned file" "1 1" "$(grep -c . "$W/pip.log") $(grep -c "^/||.*-r $PLUGIN/scripts/requirements-egress.txt\$" "$W/pip.log")"
prep; assert_eq "again: only the level, no second install" "0|SCRUB=warn|1" "$RC|$OUT|$(grep -c . "$W/pip.log")"
fresh; PIP_MODE=broken prep; assert_eq "the install fails: stopped" "1 1" "$RC $(printf '%s\n' "$OUT" | tail -1 | grep -c '^idd-comment stopped: the Markdown parser could not be installed.*Nothing was posted or changed\.$')"
fresh; cp "$W/py/python3" "$W/py2/python3"; sed -i.bak "s#\\[ -e \"$W/installed\" \\]#true#" "$W/py2/python3"
SPATH_WAS="$SPATH"; SPATH="$W/bin:$W/py:$W/py2:$SYS"; PIP_MODE=broken prep; assert_eq "another python3 on PATH has the parser: idd-comment is ready, as gh-egress.sh looks further (#580)" "0 no-install" "$RC $([ -e "$W/pip.log" ] || echo no-install)"
PIP_MODE=broken prep o/r idd-edit; assert_eq "… idd-edit is not: its helper runs on the first one" 1 "$RC"
rm -f "$W/pip.log"; prep o/r idd-edit; SPATH="$SPATH_WAS"; assert_eq "… which gets it too" "0 1" "$RC $(grep -c . "$W/pip.log")"
hold security; prep; assert_eq "a security hold: stopped" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^idd-comment stopped: .*security problem')"
hold show-first; prep; assert_eq "a show-first hold: goes on" 0 "$RC"; assert_grep "… and says what it asks for" "shows every text before it is posted (r1)" "$OUT"; hold none
prep x/other; assert_eq "a repository that is not attached: stopped" 1 "$RC"; assert_grep "… with the hint to attach it" "attach the repository" "$OUT"
for who in "" 0 true; do WHO="$who" prep; assert_eq "attended='$who': not stopped here (#918)" 0 "$RC"; assert_grep "… and told that no answer is a no" "A question nobody answers is a no" "$OUT"; done
REMOTE="" prep x/other; assert_eq "not a cloud session: silent, exit 0" "0|" "$RC|$OUT"
prep o/r idd-close; assert_eq "--for takes a closed list of skills" 2 "$RC"
# a file of the plugin is missing: "not a function" must not read as "not a cloud session" and end as ready
mkdir -p "$W/nolib/lib"; cp "$PREP" "$PLUGIN/scripts/cloud-close-prep.sh" "$W/nolib/"; cp "$PLUGIN/scripts/lib/cloud-post.sh" "$W/nolib/lib/"
for f in cloud-post-prep cloud-close-prep; do
  [ "$f" = cloud-post-prep ] && run bash "$W/nolib/$f.sh" --repo o/r --for idd-comment || run bash "$W/nolib/$f.sh" --repo o/r
  assert_eq "cloud-session.sh is missing: $f.sh stops" 2 "$RC"; assert_grep "… and says which file" "$f: scripts/lib/cloud-post.sh or cloud-session.sh is missing" "$OUT"; done

# spectra-scenario: cloud-session-runtime / a person comments and corrects in a new cloud session / the privacy level of a cloud session
while read -r private push want; do state "$private" "$push"
  prep; assert_eq "private=$private push=$push: cloud-post-prep.sh says $want" "SCRUB=$want" "$(printf '%s\n' "$OUT" | tail -1)"
  run python3 "$HELPER" run-start --default-repo o/r -- comment:1 --append --body "a line more" --reason r; assert_eq "… and so does run-start" "$want" "$(val SCRUB)"
done <<'ROWS'
false true warn
true true light
false false enforce
true false enforce
ROWS
state; echo repos/o/r > "$CLOUD_GH/fail"; run python3 "$HELPER" scrub-tier o/r; assert_eq "the repository cannot be read: enforce" enforce "$(printf '%s\n' "$OUT" | tail -1)"
assert_eq "… and no call was refused in any row" "" "$(rejected)"

# ── /idd-comment ────────────────────────────────────────────────────────────
echo "comment-cloud: /idd-comment"
text() { printf '%b' "$1" > "$W/comment.md"; }
post() { # [the value of COMMENT_SHOWN]
  fill "$COMMENT" "NUMBER='<N>'" "<N>=>7" "<OWNER/REPO>=>o/r" "<SCRUB>=>${SCRUB:-warn}" "<FILE>=>$W/comment.md" "COMMENT_SHOWN=''=>COMMENT_SHOWN='${1:-}'" || fail "the block of Step 4" "$(cat "$W/block.sh")"
  run; }
digest() { printf '%s\n' "$OUT" | sed -n 's/.*send exactly this text again with --shown \([0-9a-f]\{64\}\)$/\1/p'; }
posted() { st 'len(C) - 3'; }

# spectra-scenario: cloud-session-runtime / a person comments and corrects in a new cloud session / a comment is posted from a new container
fresh; state; text '## 📝 Note\n\nplain words\n'; post
assert_eq "a new container without Step 0.3: the gate refuses, nothing is posted (positive control)" "1 0" "$([ "$RC" != 0 ] && echo 1) $(posted)"
fill "$COMMENT" '--for idd-comment' "<OWNER/REPO>=>o/r"; run; assert_eq "Step 0.3: ready" "0 SCRUB=warn" "$RC $(printf '%s\n' "$OUT" | tail -1)"
post; assert_eq "… then Step 4 posts" "0 1" "$RC $(posted)"
for type in decision question correction link errata reply; do
  text "## $type\n\nwords\n\n<!-- idd:comment type=$type date=2026-01-01 -->\n"; post; assert_eq "type $type is posted" "0 True" "$RC $(st "C[-1]['body'].startswith('## $type')")"; done
assert_eq "no call was refused" "" "$(rejected)"
fresh; state; PIP_MODE=broken; export PIP_MODE; fill "$COMMENT" '--for idd-comment' "<OWNER/REPO>=>o/r"; run; A=$RC; post
assert_eq "the install fails: Step 0.3 stops, and Step 4 would post nothing either" "1 0 0" "$A $(posted) $(writes)"; unset PIP_MODE; : > "$W/installed"

# spectra-scenario: cloud-session-runtime / a person comments and corrects in a new cloud session / a mention is checked against the assignees
state; fill "$COMMENT" "'map(" "<OWNER/REPO>=>o/r"; run; assert_eq "Step 2.5 lists the people an issue can be assigned to" "me real-login" "$(printf '%s\n' "$OUT" | cut -f1 | tr '\n' ' ' | sed 's/ $//')"
text 'cc @real-login\n'; post; assert_eq "a login of the list: posted" "0 1" "$RC $(posted)"
text 'cc @someone-else\n'; post; assert_eq "a login that is not in it: not posted" "1 1" "$RC $(posted)"; assert_grep "… and named" "@someone-else not in collaborator list" "$OUT"
echo repos/o/r/assignees > "$CLOUD_GH/fail"; text 'cc @real-login\n'; post; assert_eq "the list cannot be read: not posted" "1 1" "$RC $(posted)"; rm -f "$CLOUD_GH/fail"
assert_eq "… and no call was refused" "" "$(rejected)"

# spectra-scenario: cloud-session-runtime / a session that shows its texts first / a comment the person saw is the comment that is sent
state; hold show-first; text '## Note\n\nshown\n'; post; D="$(digest)"
assert_eq "show-first: not posted, and the digest is printed" "17 0 64" "$RC $(posted) ${#D}"
text '## Note\n\nanother text\n'; post "$D"; assert_eq "another text with that digest: refused" "17 0" "$RC $(posted)"
text '## Note\n\nshown\n'; WHO="" post "$D"; assert_eq "nobody attends: refused" "17 0" "$RC $(posted)"
post "$D"; assert_eq "the text the person saw: posted" "0 1" "$RC $(posted)"
hold security; post "$D"; assert_eq "a security hold: refused, whatever was shown" "17 1" "$RC $(posted)"; hold none
text 'see /home/someone/x.md\n'; post; D="$(digest)"; assert_eq "the privacy line: refused" 16 "$RC"; post "$D"; assert_eq "… sent after the person saw it" "0 2" "$RC $(posted)"

# the bookmark (#524) says that it does not last
fill "$COMMENT" '# >>> spectra-bookmark'; OUT="$(cd "$REPO_DIR" && PATH="$SPATH" CLAUDE_CODE_REMOTE=true SPECTRA_RESUME=1 SPECTRA_TOPIC=t NUMBER=7 GITHUB_REPO=o/r COMMENT_URL=u OPEN_QUESTIONS_JSON='[]' bash "$W/block.sh" 2>&1)"
assert_grep "Step 7.1: the bookmark goes away with the container" "goes away with the container" "$OUT"
OUT="$(cd "$REPO_DIR" && SPECTRA_RESUME=1 SPECTRA_TOPIC=t NUMBER=7 GITHUB_REPO=o/r COMMENT_URL=u OPEN_QUESTIONS_JSON='[]' bash "$W/block.sh" 2>&1)"; assert_eq "… a local session says nothing" "" "$OUT"

# attachments: listed, not uploaded
# spectra-scenario: issue-attachments / an upload in a cloud session / an attachment in a cloud session
state true; echo x > "$W/a.png"
att() { run python3 -I "$PLUGIN/scripts/attach-upload.py" --repo o/r --issue 7 --scrub-level light --record-file "$W/rec.md" --file "$W/a.png" --desc shot "$@"; }
att; assert_eq "a private repository in a cloud session: not uploaded, exit 0" "0 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^not-uploaded	issue_7_shot.png	2	')"
assert_grep "… the list says why" "雲端 session" "$(cat "$W/rec.md")"; assert_grep "… in the block that is there already" "### Attachments not uploaded" "$(cat "$W/rec.md")"
assert_eq "… no release was asked for or made" "" "$(calls | grep release)"
att --public-policy upload --create-release yes; assert_eq "… no flag lifts it" "1 " "$(printf '%s\n' "$OUT" | grep -c '^not-uploaded') $(calls | grep release)"
att --check; assert_eq "… --check has nothing to ask" "plan	not-uploaded	cloud-session" "$OUT"

# without --record-file the list goes into the body, through the same checks: what is held back is kept, and sent once the person saw it
# spectra-scenario: issue-attachments / an upload in a cloud session / the list for the body in a session that shows its texts first
inbody() { run python3 -I "$PLUGIN/scripts/attach-upload.py" --repo o/r --issue 7 --scrub-level light --public-policy skip --file "$W/a.png" --desc shot "$@"; KEPT="$(printf '%s\n' "$OUT" | sed -n 's/^  The text is kept in \(.*\.md\)\..*$/\1/p')"; D="$(digest)"; }
sum_of() { printf '\0' | cat - "$1" | python3 -I -c 'import hashlib,sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())'; }
listed() { st 'I["body"].count("### Attachments not uploaded")'; }
: > "$W/installed"; state true; hold show-first; inbody
assert_eq "show-first: the list is not written to the body, and the digest is printed" "1 0 64" "$RC $(writes) ${#D}"
assert_eq "… the whole text is kept, and the digest is of it" "1 1 $D" "$(grep -c '^It crashes' "$KEPT") $(grep -c "issue_7_shot.png.*$(sha256sum "$W/a.png" | cut -c1-64)" "$KEPT") $(sum_of "$KEPT")"
assert_eq "… readable by this user only" 600 "$(python3 -I -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777)[2:])' "$KEPT")"
inbody --shown "$(printf '%064d' 7)"; assert_eq "… a digest of another text: refused" "1 0" "$RC $(writes)"
WHO="" inbody --shown "$D"; assert_eq "… nobody attends: refused, the list is kept" "1 0 1" "$RC $(writes) $(grep -c 'issue_7_shot.png' "$KEPT")"
inbody; inbody --shown "$D"; assert_eq "… the text the person saw: written" "0 1 []" "$RC $(listed) [$KEPT]"
state true; hold security; inbody; assert_eq "a security hold: not written, no digest, the list is kept" "1 0 0 1" "$RC $(writes) ${#D} $(grep -c 'issue_7_shot.png' "$KEPT")"; hold none
state true; python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); d["issues"]["7"]["body"] += "\na.person@corp.test\n"; json.dump(d, open(sys.argv[1], "w"))' "$CLOUD_GH/state.json"
inbody --email-attested a.person@corp.test; assert_eq "no hold, the body holds an address: the same" "1 0 64" "$RC $(writes) ${#D}"; inbody --email-attested a.person@corp.test --shown "$D"; assert_eq "… written after the person saw it" "0 1" "$RC $(listed)"
state true; hold show-first; inbody --shown abc; assert_eq "--shown is a digest: anything else is a wrong call" "2 0" "$RC $(writes)"
git -C "$REPO_DIR" remote add origin https://github.com/o/r.git; inbody --no-upload yes; git -C "$REPO_DIR" remote remove origin; assert_eq "the table of files kept here is held back in the same way" "1 0 64" "$RC $(writes) ${#D}"; assert_grep "… and kept" "### Local attachments" "$(cat "$KEPT" 2>/dev/null)"; hold none
rm -rf "$REPO_DIR/.claude" "$REPO_DIR/.gitignore"

# ── /idd-edit ───────────────────────────────────────────────────────────────
echo "comment-cloud: /idd-edit"
qstart() { fill "$EDIT" '# step: start' "<REPO>=>o/r" "<ARGS>=>$1"; run; RUN="$(val RUN)"; TARGET="$(val TARGET)"; TIER="$(val SCRUB)"; }
qprepare() { fill "$EDIT" '# step: prepare' "<RUN>=>$RUN" "'<TARGET>'=>'$TARGET'" "'<PICK>'=>''"; run; STATE="$(val STATE)"; SHOWN="$(val SHOWN)"; PREVIEW="$(val PREVIEW)"; }
qapply() { # [the value of --shown]
  fill "$EDIT" '# step: apply' "<RUN>=>$RUN" "'<TARGET>'=>'$TARGET'" "'<SCRUB>'=>'$TIER'" "'<STATE>'=>'$STATE'"
  [ $# -eq 0 ] || printf '%s --shown %s\n' "$(grep -v '^#' "$W/block.sh" | grep .)" "'$1'" > "$W/block.sh"
  run; }
qfinish() { fill "$EDIT" '# step: finish' "<RUN>=>$RUN"; run; }
new_text() { printf '%s' "$1" > "$W/new.md"; }

# spectra-scenario: cloud-session-runtime / a person comments and corrects in a new cloud session / every mode of idd-edit runs to its end over REST
fresh; state
qstart "comment:1 --append --body 'one line more' --reason 'why'"
assert_eq "run-start in a new container: the packages are installed, the level is warn" "0 1 warn" "$RC $(grep -c . "$W/pip.log") $TIER"
qprepare; assert_eq "--append is prepared" 0 "$RC"; assert_grep "… and says that the backup does not last" "the backup is in this cloud container" "$OUT"; assert_eq "… no digest is asked for" "" "$SHOWN"
qapply; assert_eq "… applied" "0 edited" "$RC $(val RESULT)"; qfinish; assert_eq "… finished" 0 "$RC"; assert_grep "… the comment has the line" "one line more" "$(body_of 1)"
new_text 'a whole new text'; qstart "comment:1 --replace --scope whole-comment --body-file '$W/new.md' --reason 'why'"; qprepare; BACKUP="$(val BACKUP)"; qapply; assert_eq "--replace" "0 edited" "$RC $(val RESULT)"; qfinish
assert_grep "… the comment is the new text" "a whole new text" "$(body_of 1)"
qstart "'#7' --last --prepend-note --reason 'out of date'"; qprepare; qapply "$SHOWN"; assert_eq "--prepend-note, the last comment of #7" "0 edited" "$RC $(val RESULT)" ; qfinish
state; new_text 'the corrected text'; qstart "comment:1 --correct --section '## Note' --body-file '$W/new.md' --note 'now right'"; qprepare
assert_eq "--correct: said before the write that the archive does not last" "0 container-only 0" "$RC $(val ARCHIVE) $(writes)"; assert_grep "… and where the text from before is afterwards" "edit history on GitHub" "$OUT"
qapply; BID="$(val BACKUP_ID)"; assert_eq "… applied" "0 edited" "$RC $(val RESULT)"; qfinish; assert_grep "… the report says it again" "歸檔只在這個雲端 container" "$OUT"
assert_eq "… the wrong text is replaced" "True False" "$(st "'the corrected text' in C[0]['body']") $(st "'the first wrong text' in C[0]['body']")"
qstart "issue:7 --correct --section '## Expected' --body-file '$W/new.md'"; qprepare; qapply; assert_eq "--correct of the issue body" "0 edited" "$RC $(val RESULT)"; qfinish
qstart "issue:7 --append --body 'one line more' --reason 'why'"; qprepare; qapply; assert_eq "--append to the issue body" "0 edited" "$RC $(val RESULT)"; qfinish
assert_eq "no call of any mode was refused" "" "$(rejected)"
fresh; PIP_MODE=broken run python3 "$HELPER" run-start --default-repo o/r -- comment:1 --append --body x --reason r
assert_eq "the install fails: run-start stops with 1 and no run" "1 0 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^RUN=') $(printf '%s\n' "$OUT" | grep -c '^idd-edit stopped: ')"; : > "$W/installed"

# an own comment through --type errata: the author check, then the correction above
# spectra-scenario: cloud-session-runtime / a person comments and corrects in a new cloud session / an errata of the person's own comment is a correction
state; errata() { fill "$COMMENT" "validate-target '<TARGET_COMMENT>'" "<TARGET_COMMENT>=>$1" "<REPO>=>o/r"; run; }
errata 1; assert_eq "errata: an own comment goes to --correct" 0 "$RC"
new_text '## Note

errata text'; qstart "comment:1 --repo o/r --correct --scope whole-comment --body-file '$W/new.md' --note 'right now'"; qprepare; qapply; qfinish; assert_eq "… which ends with 0, and the comment is corrected" "0 True" "$RC $(st "'errata text' in C[0]['body']")"
errata 2; assert_eq "errata: someone else's is answered with a comment" 4 "$RC"; assert_grep "… another account of the person's own: from a local session" "from a local session of that account" "$OUT"; refute_grep "… not by switching here" "gh auth switch" "$OUT"
assert_eq "no call was refused" "" "$(rejected)"

# spectra-scenario: cloud-session-runtime / a session that shows its texts first / an edit is applied after the person saw the whole preview
echo "comment-cloud: /idd-edit in a session that shows its texts first"
for mode in append correct; do
  state; hold show-first
  case "$mode" in append) qstart "comment:1 --append --body 'shown line' --reason 'why'" ;; correct) new_text 'shown line'; qstart "comment:1 --correct --section '## Note' --body-file '$W/new.md'" ;; esac
  qprepare; assert_eq "$mode: prepare prints the digest of the preview" "0 $(printf '\0' | cat - "$PREVIEW" | python3 -I -c 'import hashlib,sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())')" "$RC $SHOWN"
  OLD="$(ls "$REPO_DIR/.claude/.idd/archive/edits" 2>/dev/null | wc -l | tr -d ' ')"
  qapply; assert_eq "$mode: apply without it: exit 2, nothing written, nothing recorded" "2 0" "$RC $(writes)"; assert_grep "… and it says what is missing" "has to see the whole text first" "$OUT"
  qapply "$(printf '%064d' 7)"; assert_eq "$mode: a digest of another text: the same" "2 0" "$RC $(writes)"
  assert_eq "$mode: nothing was archived for it" "$OLD" "$(ls "$REPO_DIR/.claude/.idd/archive/edits" 2>/dev/null | wc -l | tr -d ' ')"
  qapply "$SHOWN"; assert_eq "$mode: with it, the same run goes on" "0 edited" "$RC $(val RESULT)"; assert_grep "… and the comment has the text" "shown line" "$(body_of 1)"
  qfinish; assert_eq "$mode: finish" 0 "$RC"
done
hold none; state; qstart "comment:3 --append --body 'a line' --reason 'why'"; qprepare; assert_eq "the comment holds an email address, no hold: the person sees the whole text too" "0 64" "$RC ${#SHOWN}"
qapply; assert_eq "… not applied without it" "2 0" "$RC $(writes)"; qapply "$SHOWN"; assert_eq "… and with it" "0 edited" "$RC $(val RESULT)"; qfinish
state; qstart "comment:1 --append --body 'gh""p_abcdefgh' --reason 'why'"; qprepare; assert_eq "a credential: refused at prepare, no digest" "4 egress []" "$RC $(val REASON) [$SHOWN]"; qfinish
new_text '## Note

text'; for mode in "--append --reason r" "--correct --scope whole-comment"; do
  state; hold none; qstart "comment:1 $mode --body-file '$W/new.md'"; qprepare; hold security; OLD="$(ls "$REPO_DIR/.claude/.idd/archive/edits" | wc -l | tr -d ' ')"
  qapply; assert_eq "$mode: a security hold set after the preview: refused, nothing written or archived" "4 egress 0 $OLD" "$RC $(val REASON) $(writes) $(ls "$REPO_DIR/.claude/.idd/archive/edits" | wc -l | tr -d ' ')"; qfinish; assert_eq "… the run ends with 4" 4 "$RC"; done
qstart "comment:1 --append --body x --reason r"; assert_eq "a security hold: run-start stops" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^idd-edit stopped: .*security')"; hold none

# correct-prepare and correct-apply, the two steps without a run, take the same digest
alone() { new_text 'shown line'; run python3 "$HELPER" correct-prepare --target comment:1 --repo o/r --section '## Note' --body-file "$W/new.md" --scrub-attested warn; WORK="$(val WORK)"; STATE="$(val STATE)"; SHOWN="$(val SHOWN)"; }
state; hold show-first; alone; assert_eq "correct-prepare prints the digest" "0 64" "$RC ${#SHOWN}"
run python3 "$HELPER" correct-apply --work "$WORK" --state "$STATE"; assert_eq "… correct-apply without it: exit 2, nothing written, the preview stays" "2 0 1" "$RC $(writes) $(ls "$WORK" 2>/dev/null | grep -c '^preview.md$')"
run python3 "$HELPER" correct-apply --work "$WORK" --state "$STATE" --shown "$(printf '%064d' 7)"; assert_eq "… a digest of another text: the same" "2 0" "$RC $(writes)"
run python3 "$HELPER" correct-apply --work "$WORK" --state "$STATE" --shown "$SHOWN"; assert_eq "… with it: edited, the working copy is gone" "0 edited 0" "$RC $(val RESULT) $(ls -d "$WORK" 2>/dev/null | grep -c .)"
state; hold none; alone; hold security; run python3 "$HELPER" correct-apply --work "$WORK" --state "$STATE"; assert_eq "… a security hold set after the preview: refused" "4 egress 0" "$RC $(val REASON) $(writes)"; hold none

# spectra-scenario: correction-archive / Restore in a cloud session that holds its posts
# spectra-scenario: cloud-session-runtime / a session that shows its texts first / restore and the recovery by hand ask the hold
echo "comment-cloud: restore"
correct_once() { state; hold none; new_text '## Note

the corrected text'; qstart "comment:${1:-1} --correct --scope whole-comment --body-file '$W/new.md'"; qprepare; qapply ${SHOWN:+"$SHOWN"}; BID="$(val BACKUP_ID)"; qfinish; : > "$CLOUD_GH/calls.log"; }
restore() { fill "$EDIT" "restore '<BACKUP_ID>'" "<BACKUP_ID>=>$BID" "<REPO>=>o/r"; [ $# -eq 0 ] || printf '%s --shown %s\n' "$(grep . "$W/block.sh")" "$1" > "$W/block.sh"; run; }
correct_once; fill "$EDIT" "restore --target" "<TARGET>=>comment:1" "<REPO>=>o/r"; run; assert_grep "the version is offered while the container lives" "BACKUP_ID=$BID" "$OUT"
hold security; restore; assert_eq "security: not restored" "4 0" "$RC $(writes)"; restore "$(printf '%064d' 7)"; assert_eq "… whatever is passed" "4 0" "$RC $(writes)"
hold show-first; WHO="" restore; assert_eq "show-first, nobody there: not restored, no digest" "4 0 []" "$RC $(writes) [$(val SHOWN)]"
# spectra-scenario: correction-archive / Restore in a cloud session nobody attends
hold none; for who in "" 0 true; do WHO="$who" restore; assert_eq "no hold, attended='$who': not restored either, the text of today stays" "4 0 []" "$RC $(writes) [$(val SHOWN)]"; done; assert_grep "… and says why" "nobody attends this cloud session" "$OUT"
hold show-first
restore; S="$(val SHOWN)"; assert_eq "show-first: not restored, the digest is printed" "4 0 64" "$RC $(writes) ${#S}"; refute_grep "… and nothing of the archived text" "first wrong" "$OUT"; assert_grep "… the person reads it on GitHub" "edit history on GitHub" "$OUT"
restore "$S"; assert_eq "… restored after they agreed" "0 True" "$RC $(st "'the first wrong text' in C[0]['body']")"
correct_once 3; restore; assert_eq "no hold, but the archived text holds an address: the same rule" "4 0 64" "$RC $(writes) $(val SHOWN | tr -d '\n' | wc -c | tr -d ' ')"; refute_grep "… and the address is not printed" "a.person" "$OUT"
correct_once; restore; assert_eq "no hold, plain words: restored" "0 True" "$RC $(st "'the first wrong text' in C[0]['body']")"
chmod -R u+rwx "$REPO_DIR/.claude"; rm -rf "$REPO_DIR/.claude"
fill "$EDIT" "restore --target" "<TARGET>=>comment:1" "<REPO>=>o/r"; run; assert_eq "another container: no archive" 2 "$RC"; assert_grep "… and where to look" "edit history on GitHub" "$OUT"
byhand() { fill "$EDIT" "idd_cloud_may_post '<the BACKUP=" "<REPO>=>o/r" "<id>=>1" "<the BACKUP= path from Step 2>=>$W/back.md" "<SHOWN>=>${1:-}"; run; }
state; printf 'the text of the backup\n' > "$W/back.md"
hold security; byhand; assert_eq "by hand, security: not written" "1 0" "$RC $(writes)"
hold show-first; byhand; assert_eq "by hand, show-first: not written, the digest is printed" "1 0 64" "$RC $(writes) $(printf '%s' "$OUT" | wc -c | tr -d ' ')"; byhand "$OUT"; assert_eq "… written after the person agreed" "0 True" "$RC $(st "C[0]['body'].startswith('the text of the backup')")"
hold none; state; WHO="" byhand; assert_eq "by hand, nobody there: not written" "1 0" "$RC $(writes)"; assert_grep "… and says why" "nobody attends this cloud session" "$OUT"
hold none; state; byhand; assert_eq "by hand, no hold: written" "0 True" "$RC $(st "C[0]['body'].startswith('the text of the backup')")"

# spectra-scenario: cloud-session-runtime / a session that shows its texts first / what has to be asked is not written when nobody attends
echo "comment-cloud: nobody attends"
new_text '## Note

other words'; printf '## Note\n\nx\n<!-- idd:comment type=reply points-from=user-pasted -->\n' > "$W/reply.md"
while IFS='|' read -r private push want args; do state "$private" "$push"
  WHO="" qstart "$args"; WHO="" qprepare; assert_eq "push=$push, ${args%% --body*}: $want" "$want" "$RC $(val REASON)"; WHO="" qfinish; assert_eq "… nothing was written" 0 "$(writes)"
done <<ROWS
false|true|4 unattended|comment:1 --append --body-file '$W/new.md' --reason r
false|true|4 unattended|comment:1 --replace --scope whole-comment --body-file '$W/new.md' --reason r
false|true|4 unattended|comment:1 --prepend-note --reason r
false|false|4 unattended|comment:1 --correct --scope whole-comment --body-file '$W/new.md'
true|true|4 unattended|comment:1 --correct --scope whole-comment --body-file '$W/reply.md'
false|true|0 |comment:1 --correct --scope whole-comment --body-file '$W/new.md'
ROWS

# ── reopen ──────────────────────────────────────────────────────────────────
# spectra-scenario: cloud-session-runtime / a person comments and corrects in a new cloud session / a reopen in a cloud session updates the Current Status
echo "comment-cloud: /idd-close reopens"
fresh; state; fill "$CLOSE" 'gh issue reopen <N>' "<N>=>7" "<owner/repo>=>o/r"
assert_grep "the block still hands the comment to /idd-comment" '/idd-comment #7 --type note --body "Reopen：' "$(cat "$W/block.sh")"
grep -v '^/idd-comment' "$W/block.sh" > "$W/b2.sh"; cp "$W/b2.sh" "$W/block.sh"
assert_eq "… and makes the session ready for that comment before it reopens" "1" "$(awk '/cloud-post-prep\.sh.*--for idd-comment \|\| exit 1/ {p = NR} /^gh issue reopen/ {r = NR} END {print (p && r && p < r) ? 1 : 0}' "$W/block.sh")"
PIP_MODE=broken run; assert_eq "… the comment could not be posted: the issue stays closed" "1 closed" "$RC $(st 'I["state"]')"
run; assert_eq "the issue is open again" "0 open" "$RC $(st 'I["state"]')"
fill "$COMMENT" '--for idd-comment' "<OWNER/REPO>=>o/r"; run; text '## 📝 Note\n\nReopen：the reason no longer holds\n'; post; assert_eq "Step 4 of idd-comment posts the reason" "0 True" "$RC $(st 'C[-1]["body"].count("Reopen") == 1')"
fill "$PLUGIN/skills/idd-update/SKILL.md" 'UPDATED_BODY=$(printf'
OUT="$(cd "$REPO_DIR" && PATH="$SPATH" CLAUDE_CODE_REMOTE=true CLAUDE_CODE_SESSION_ATTENDED=1 NUMBER=7 GITHUB_REPO=o/r SCRUB_LEVEL=warn NEW_STATUS=$'---\n\n## Current Status\n\n**Phase**: diagnosed\n\n### Blocking\n\n- (none)\n' bash "$W/block.sh" 2>&1)"; RC=$?
assert_eq "… and idd-update, its Step 6, replaces the Current Status" "0 1 0" "$RC $(st 'I["body"].count("**Phase**: diagnosed")') $(st 'I["body"].count("**Phase**: closed")')"
assert_eq "no call was refused" "" "$(rejected)"
assert_eq "Step 6 of idd-comment is that call" 1 "$(grep -c '^Skill(skill="issue-driven-dev:idd-update", args="#NNN")$' "$COMMENT")"
refute_output_grep "idd-close has no way of its own for the comment of a reopen" '| Reopen |' "$CLOSE"

# ── a local session ─────────────────────────────────────────────────────────
echo "comment-cloud: outside a cloud session"
mkdir -p "$W/lbin"; cat > "$W/lbin/gh" <<L
#!/usr/bin/env bash
echo "LOCAL \$*" >> "$CLOUD_GH/calls.log"
case "\$*" in
  "repo view o/r --json viewerPermission,isPrivate") echo '{"viewerPermission":"WRITE","isPrivate":true}' ;;
  *collaborators*) echo '[{"login":"real-login","name":"Real"}]' ;;
  *) exec "$W/bin/gh" "\$@" ;;
esac
L
chmod +x "$W/lbin/gh"; SPATH="$W/lbin:$SPATH"; REMOTE=""; WHO=""; hold security
state; fill "$COMMENT" '--for idd-comment' "<OWNER/REPO>=>o/r"; run; assert_eq "Step 0.3 prints nothing and asks nothing" "0||" "$RC|$OUT|$(calls)"
text 'cc @real-login\n'; post; assert_eq "Step 4: the list is the collaborators, and a cloud hold is not read" "0 1 0" "$RC $(calls | grep -c '^LOCAL api repos/o/r/collaborators ') $(calls | grep -c assignees)"
state; qstart "comment:1 --append --body 'one line more' --reason 'why'"; assert_eq "idd-edit asks gh for the repository, as before" "light 1" "$TIER $(calls | grep -c '^LOCAL repo view o/r --json viewerPermission,isPrivate$')"
qprepare; assert_eq "… prepare says nothing about a container" "0 0" "$RC $(printf '%s\n' "$OUT" | grep -cE 'cloud|^SHOWN=|^ARCHIVE=')"; qapply; assert_eq "… and it is applied" "0 edited" "$RC $(val RESULT)"; qfinish
state; correct_local() { new_text '## Note

the corrected text'; qstart "comment:1 --correct --scope whole-comment --body-file '$W/new.md'"; qprepare; }; correct_local
assert_eq "--correct prints no ARCHIVE= line" "0 0" "$RC $(printf '%s\n' "$OUT" | grep -cE 'cloud|^SHOWN=|^ARCHIVE=')"; qapply; BID="$(val BACKUP_ID)"; qfinish; refute_grep "… nor says it in the report" "container" "$OUT"
restore; assert_eq "restore writes, the cloud hold is not read" "0 True" "$RC $(st "'the first wrong text' in C[0]['body']")"
state; byhand; assert_eq "so does the recovery by hand" "0 1" "$RC $(calls | grep -c '^LOCAL api repos/o/r/issues/comments/1 -X PATCH')"; hold none

# ── text ────────────────────────────────────────────────────────────────────
echo "comment-cloud: the text"
REF="$PLUGIN/references/claude-code-remote-tools.md"
for f in "$COMMENT" "$EDIT"; do assert_output_grep "$(basename "$(dirname "$f")"): the closed list of what differs" '封閉列舉，不得依性質相似類推' "$f"; done
assert_eq "idd-issue: the closed table of attach-upload.py names the cloud session where nothing is uploaded" 1 "$(grep 'not-uploaded<TAB>檔名' "$PLUGIN/skills/idd-issue/SKILL.md" | grep -c '雲端 session')"
assert_eq "the reference no longer lists them as not ported" 0 "$(grep 'not ported' "$REF" | grep -cE 'idd-comment|idd-edit')"
assert_eq "… nor does the README" 0 "$(tr '\n' ' ' < "$PLUGIN/README.md" | grep -oE '[^.]*not ported' | grep -cE 'idd-comment|idd-edit')"
print_summary "comment-cloud (#958)"

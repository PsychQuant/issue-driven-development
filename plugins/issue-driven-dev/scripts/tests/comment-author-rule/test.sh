#!/usr/bin/env bash
# Test: scripts/lib/commentauthor.py — one rule for "whose comment counts" (#840), shared by the Diagnosis read
# (scripts/lib/diagnosis.py, #444) and by `spec-change.py plan` and `ic` when the caller asks for it.
#
# Before #840 only the Diagnosis read accepted a comment by the account running the pipeline. On a repository
# that account cannot write to, its own Implementation Plan and Implementation Complete have the association
# NONE: `plan` answered `none` and `ic` printed nothing.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SPEC="$PLUGIN/scripts/spec-change.py"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/version-under-test.sh"  # IDD_TEST_BIN: the Swift version (#744)

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
RUN_ROOT="$(plugin_under_test "$PLUGIN" "$WORK")" || exit 1
STUB="$WORK/bin"; mkdir -p "$STUB"
# A gh that answers only `gh api user --jq .login`, from $ME_LOGIN; $ME_FAIL=1 makes it fail. Each call is logged.
cat > "$STUB/gh" <<'GH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GH_LOG"
[ "${ME_FAIL:-}" = 1 ] && { echo "gh: HTTP 401" >&2; exit 1; }
[ "$1 $2" = "api user" ] && { printf '%s\n' "${ME_LOGIN:-}"; exit 0; }
echo "unexpected gh $*" >&2; exit 1
GH
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$STUB/gh"
export GH_LOG="$WORK/gh.log"; : > "$GH_LOG"
asked() { wc -l < "$GH_LOG" | tr -d ' '; }

# c <association> <login> <body, JSON-escaped> → one comment as the REST API returns it
c() { printf '{"id":%s,"author_association":"%s","user":{"login":"%s"},"body":"%s"}' "$ID" "$1" "$2" "$3"; }
ID=7
# sc <subcommand> <json> [args…] [-- env…]: stdout in $OUT, exit code in $RC
sc() { local sub="$1" json="$2"; shift 2; local args=() envs=()
  while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do args+=("$1"); shift; done
  [ "$#" -gt 0 ] && shift
  while [ "$#" -gt 0 ]; do envs+=("$1"); shift; done
  printf '%s' "$json" > "$WORK/c.json"; : > "$GH_LOG"
  OUT=$(env PATH="$STUB:$PATH" ${envs[@]+"${envs[@]}"} python3 "$RUN_ROOT/scripts/spec-change.py" "$sub" --comments "$WORK/c.json" ${args[@]+"${args[@]}"} 2>"$WORK/err"); RC=$?; }
f() { printf '%s' "$OUT" | python3 -c 'import json,sys; print(json.load(sys.stdin).get(sys.argv[1]))' "$1"; }

IC='## Implementation Complete\n\n**Spec**: no behaviour change (a)'
PLAN='## Implementation Plan\n\n**Spec plan**: change idd-7-x'
OP=(--authors writers-or-operator)

# spec-example: spec-on-every-issue / whose plan and Implementation Complete count
echo "comment-author-rule: spec-change.py ic"
sc ic "[$(c NONE me "$IC")]" -- ME_LOGIN=me
assert_exit "ic, as before: exit 0" 0 "$RC"
assert_eq "ic, as before: a comment by an account that cannot write is not chosen" "" "$OUT"
assert_eq "ic, as before: gh is not asked" 0 "$(asked)"
sc ic "[$(c NONE me "$IC")]" "${OP[@]}" -- ME_LOGIN=me
assert_exit "ic, operator asked for: exit 0" 0 "$RC"
assert_grep "ic: the operator's own comment is chosen" 'no behaviour change (a)' "$OUT"
assert_eq "ic: gh was asked once" 1 "$(asked)"
sc ic "[$(c CONTRIBUTOR Me "$IC")]" "${OP[@]}" -- ME_LOGIN=me
assert_grep "ic: the login is compared without letter case" 'no behaviour change (a)' "$OUT"
sc ic "[$(c NONE stranger "$IC")]" "${OP[@]}" -- ME_LOGIN=me
assert_eq "ic: another account that cannot write is not chosen" "" "$OUT"
sc ic "[$(c NONE me "$IC")]" "${OP[@]}" -- ME_FAIL=1
assert_exit "ic: a lookup that fails still exits 0" 0 "$RC"
assert_eq "ic: … and the comment stays out" "" "$OUT"
sc ic "[$(c NONE me "$IC")]" "${OP[@]}" -- ME_LOGIN=
assert_eq "ic: an empty login matches no comment" "" "$OUT"
sc ic "[$(c OWNER boss "$IC"),$(c NONE me '## Implementation Complete\n\n**Spec**: change idd-9-y')]" "${OP[@]}" -- ME_LOGIN=me
assert_grep "ic: the newest of the comments that count wins" 'idd-9-y' "$OUT"
sc ic "[$(c OWNER boss "$IC"),$(c NONE stranger '## Implementation Complete\n\n**Spec**: change idd-9-y')]" "${OP[@]}" -- ME_LOGIN=me
refute_grep "ic: a later comment by a stranger does not replace the owner's" 'idd-9-y' "$OUT"
sc ic "[$(c OWNER boss "$IC"),$(c MEMBER dev "$IC")]" "${OP[@]}" -- ME_LOGIN=me
assert_eq "ic: gh is not asked when every candidate can write" 0 "$(asked)"
sc ic "[$(c NONE a "$IC"),$(c NONE b "$IC"),$(c NONE c "$IC")]" "${OP[@]}" -- ME_LOGIN=me
assert_eq "ic: gh is asked at most once in a run" 1 "$(asked)"
sc ic "[$(c NONE me 'just a remark')]" "${OP[@]}" -- ME_LOGIN=me
assert_eq "ic: gh is not asked for a comment that is no candidate" 0 "$(asked)"
sc ic "[$(c OWNER boss "$IC")]" --authors everyone
assert_exit "ic: an unknown --authors value is a usage error" 64 "$RC"
sc ic "[$(c NONE me "$IC")]" --authors writers -- ME_LOGIN=me
assert_eq "ic: --authors writers is the default" "" "$OUT"

echo "comment-author-rule: spec-change.py plan"
sc plan "[$(c NONE me "$PLAN")]" -- ME_LOGIN=me
assert_eq "plan, as before: none" none "$(f form)"
sc plan "[$(c NONE me "$PLAN")]" "${OP[@]}" -- ME_LOGIN=me
assert_eq "plan: the operator's own plan is read" change "$(f form)"
assert_eq "plan: … with its change" idd-7-x "$(f change)"
assert_eq "plan: … and its comment id" "$ID" "$(f comment_id)"
sc plan "[$(c NONE stranger "$PLAN")]" "${OP[@]}" -- ME_LOGIN=me
assert_eq "plan: a stranger's plan is not read" none "$(f form)"
assert_grep "plan: … and the reason names both kinds of author" "account running" "$(f reason)"
sc plan "[$(c OWNER boss '## Implementation Plan (Plan tier)\n\n**Spec plan**: change idd-7-x'),$(c NONE stranger "$PLAN")]" "${OP[@]}" -- ME_LOGIN=me
assert_eq "plan: an approved plan stays the newest when a stranger posts after it" True "$(f approved_plan)"
# spec-example: spec-on-every-issue / idd-implement detects an approved plan
sc plan "[$(c NONE me '## Implementation Plan (Plan tier)\n\n**Spec plan**: change idd-7-x')]" "${OP[@]}" -- ME_LOGIN=me
assert_eq "plan: an approved plan by the operator is an approved plan for the caller that asks" "True change" "$(f approved_plan) $(f form)"
sc plan "[$(c NONE me '## Implementation Plan (Plan tier)\n\n**Spec plan**: change idd-7-x')]" -- ME_LOGIN=me
assert_eq "plan: … and is not read without --authors" "False none" "$(f approved_plan) $(f form)"
sc plan "[$(c NONE me "$PLAN")]" "${OP[@]}" --spec-change idd-7-x -- ME_LOGIN=me
assert_exit "plan: --spec-change still works with --authors" 0 "$RC"
sc plan "[$(c NONE me "$PLAN")]" "${OP[@]}" -- ME_FAIL=1
assert_eq "plan: a lookup that fails leaves the plan out" none "$(f form)"

echo "comment-author-rule: the rule itself, and its other readers"
py() { env PATH="$STUB:$PATH" "$@" python3 - "$PLUGIN/scripts/lib"; }
OUT=$(py ME_LOGIN=me <<'PY'
import sys
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import commentauthor, diagnosis
rule = commentauthor.Rule("me")
rows = [("OWNER", "x"), ("MEMBER", "x"), ("COLLABORATOR", "x"), ("NONE", "me"), ("CONTRIBUTOR", "ME"), ("NONE", "x"), ("NONE", "")]
print(" ".join("yes" if rule.counts({"author_association": a, "login": l}) else "no" for a, l in rows))
print(" ".join("yes" if commentauthor.Rule(None).counts({"author_association": a, "login": l}) else "no" for a, l in rows))
print(diagnosis.TRUSTED is commentauthor.TRUSTED, diagnosis.latest([{"author_association": "NONE", "login": "me", "body": "## Diagnosis"}], "me")[0] != "")
print(commentauthor.Rule(commentauthor.gh_login).counts({"authorAssociation": "NONE", "author": {"login": "me"}}))
# with `writes` (#1029)
asked, logins = [], []
def operator():
    logins.append(1)
    return "me"
def writes(login):
    asked.append(login)
    return {"w": True, "r": False}[login.lower()]
def says(rule, *rows):
    return " ".join("yes" if rule.counts({"author_association": a, "login": l}) else "no" for a, l in rows)
print(says(commentauthor.Rule(operator, writes), ("OWNER", "x")), len(asked), len(logins))
rule = commentauthor.Rule(operator, writes)
print(says(rule, ("MEMBER", "w"), ("MEMBER", "r"), ("COLLABORATOR", "W"), ("COLLABORATOR", "R"), ("MEMBER", "ME"), ("NONE", "me"),
           ("NONE", "w"), ("CONTRIBUTOR", "w"), ("MEMBER", "")), asked, len(logins))
print(says(commentauthor.Rule(None, writes), ("MEMBER", "w"), ("MEMBER", "r"), ("NONE", "me")))
def breaks(login):
    raise OSError("no answer")
try:
    print(says(commentauthor.Rule("me", breaks), ("MEMBER", "w")))
except OSError as exc:
    print("raises", exc)
row = lambda a, l: {"author_association": a, "login": l, "body": "## Diagnosis\n\n" + l}
print(diagnosis.latest([row("OWNER", "w"), row("NONE", "x"), row("MEMBER", "r"), {"body": "a remark"}], "me", writes))
PY
)
assert_eq "the rule: writers, and the operator by login" "yes yes yes yes yes no no" "$(printf '%s\n' "$OUT" | sed -n 1p)"
assert_eq "the rule without an operator: writers only" "yes yes yes no no no no" "$(printf '%s\n' "$OUT" | sed -n 2p)"
assert_eq "the Diagnosis read uses the same definition" "True True" "$(printf '%s\n' "$OUT" | sed -n 3p)"
assert_eq "the login can come from gh, under the names gh issue view prints" "True" "$(printf '%s\n' "$OUT" | sed -n 4p)"
# #1029: a reader that has GitHub asked; the association of a member does not say that they can write
assert_eq "with GitHub asked: an OWNER counts, and nothing is asked" "yes 0 0" "$(printf '%s\n' "$OUT" | sed -n 5p)"
assert_eq "… a member or a collaborator counts who can write, or who is the operator; each is asked about once" \
  "yes no yes no yes yes no no no ['w', 'r'] 1" "$(printf '%s\n' "$OUT" | sed -n 6p)"
assert_eq "… without an operator as well" "yes no no" "$(printf '%s\n' "$OUT" | sed -n 7p)"
assert_eq "… an answer that did not come is not a no" "raises no answer" "$(printf '%s\n' "$OUT" | sed -n 8p)"
assert_eq "… the Diagnosis read from the newest back, with how many were left out" "('## Diagnosis\n\nw', 2)" "$(printf '%s\n' "$OUT" | sed -n 9p)"
refute_grep "spec-change.py has no TRUSTED tuple of its own" '^TRUSTED = ' "$(cat "$SPEC")"
MD="$PLUGIN/scripts/meeting-deliverable.py"
refute_grep "meeting-deliverable.py has no TRUSTED set of its own" '^TRUSTED = ' "$(cat "$MD")"
assert_grep "meeting-deliverable.py says why it reads writers only" '#840' "$(cat "$MD")"
printf '%s' "[$(c NONE me '## Meeting Plan\n\n### Phase C\n- [ ] x')]" > "$WORK/m.json"
env PATH="$STUB:$PATH" ME_LOGIN=me python3 "$MD" --comments-file "$WORK/m.json" >/dev/null 2>&1
assert_exit "the meeting gate of the close still reads writers only" 3 $?

echo "comment-author-rule: who asks for the operator"
IMPL="$PLUGIN/skills/idd-implement/SKILL.md"; REF="$PLUGIN/references/spec-wrapper.md"
VERIFY="$PLUGIN/skills/idd-verify/SKILL.md"; CLOSE="$PLUGIN/skills/idd-close/SKILL.md"
calls() { grep -F "spec-change.py\" $1 --comments" "$2"; }
assert_eq "every plan lookup of idd-implement asks for the operator" "" "$(calls plan "$IMPL" | grep -vF -- '--authors writers-or-operator')"
assert_true "… and there is one" "[ -n \"\$(grep -F 'spec-change.py\" plan --comments' '$IMPL')\" ]"
assert_eq "every plan lookup of the contract asks for the operator" "" "$(calls plan "$REF" | grep -vF -- '--authors writers-or-operator')"
assert_eq "idd-verify reads the Implementation Complete with the operator" "" "$(calls ic "$VERIFY" | grep -vF -- '--authors writers-or-operator')"
assert_eq "the close gate keeps writers only" "" "$(calls ic "$CLOSE" | grep -F -- '--authors')"
S2I="$(sed -n '/^### Step 2: /,/^### Step 3/p' "$IMPL")"
assert_grep "idd-implement Step 2 counts a Spec tasks comment by the account running the run" '執行這次流程的帳號' "$(printf '%s\n' "$S2I" | grep -F '就不再貼')"
assert_grep "the contract says the same about the Spec tasks comment" '執行這次流程的帳號' "$(grep -F '就不再貼' "$REF")"

print_summary "comment-author-rule"

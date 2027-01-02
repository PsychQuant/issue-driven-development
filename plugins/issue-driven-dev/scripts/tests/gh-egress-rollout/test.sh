#!/usr/bin/env bash
# test.sh — drift-guard for the #226 gh-egress wider rollout (Phase 2 of #202).
#
# Phase 1 wired only idd-issue; every other skill's comment/edit egress went
# raw `gh issue comment|edit` — no attestation gate, no privacy/mention nets,
# leaving #117's headline scenario (comment @mention) mechanically unenforced.
# This suite locks the Phase-2 wiring: each rolled-out SKILL routes its
# executable comment/edit call sites through scripts/gh-egress.sh with a
# --scrub-attested level, and the exact pre-rollout raw call lines are GONE
# (refuted verbatim, so a revert or a copy-paste regression turns RED).
#
# Whitelist (deliberately NOT wired / not egress):
#   - `gh issue close`            — not a content egress verb (wrapper scope is
#                                   create|comment|edit per #202 D2)
#   - writes that carry no body (labels, assignees, milestone). Writes to pull requests themselves
#     (gh pr create / gh pr edit / gh api …/pulls) are NO LONGER excused (#832): they route through
#     the wrapper's pr-create and pr-edit verbs. The closed list is in scripts/egress-callsites.py
#   - audit-block PATCH surgery is NO LONGER excused (#483): comment PATCHes route
#     through the wrapper's edit-comment verb, like idd-edit's since #273
#   - prose/table MENTIONS of `gh issue comment` (rules text, rationale) — only
#     executable call lines were wired
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
SK="$PLUGIN_ROOT/skills"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"

# ── every rolled-out skill routes egress through the wrapper ──
# #273: comment surgery wired — the raw Step-6 PATCH line is refuted verbatim
refute_output_grep "idd-edit: raw Step-6 comment PATCH gone (#273)" 'issues/comments/$COMMENT_ID \' "$SK/idd-edit/SKILL.md"
# #351 round 9: idd-edit's writes moved into its helper (shell state did not
# survive the user's confirmation); the helper dispatches through the wrapper.
EDIT_HELPER="$SK/../scripts/idd-edit-helper.py"
assert_output_grep "idd-edit: the helper writes via the edit-comment verb" '_egress(["edit-comment", num' "$EDIT_HELPER"
assert_output_grep "idd-edit: the helper runs gh-egress.sh" '"gh-egress.sh")' "$EDIT_HELPER"
assert_output_grep "idd-edit: the helper carries a scrub attestation" '"--scrub-attested", tier] + _mention_args(st["mentions"])' "$EDIT_HELPER"
assert_output_grep "idd-edit: the SKILL attests after its privacy review" "--scrub-attested '<SCRUB>'" "$SK/idd-edit/SKILL.md"

for sk in idd-comment idd-diagnose idd-implement idd-verify idd-close idd-update; do
  assert_output_grep "$sk: routes egress via gh-egress.sh" "gh-egress.sh" "$SK/$sk/SKILL.md"
  assert_output_grep "$sk: carries a scrub attestation"    "--scrub-attested" "$SK/$sk/SKILL.md"
done

# ── the exact pre-rollout raw call lines are gone (verbatim refutes) ──
refute_output_grep "idd-comment: raw body-file comment gone" \
  'gh issue comment $NUMBER --repo $GITHUB_REPO --body-file /tmp/idd-comment-$$.md' \
  "$SK/idd-comment/SKILL.md"
refute_output_grep "idd-diagnose: raw diagnosis-report comment gone" \
  'gh issue comment $NUMBER --repo $GITHUB_REPO --body "$DIAGNOSIS_REPORT"' \
  "$SK/idd-diagnose/SKILL.md"
refute_output_grep "idd-implement: raw implementation-plan comment gone" \
  'gh issue comment $NUMBER --repo $GITHUB_REPO --body "$IMPLEMENTATION_PLAN"' \
  "$SK/idd-implement/SKILL.md"
refute_output_grep "idd-verify: raw merged-findings comment gone" \
  'gh issue comment $NUMBER --repo $GITHUB_REPO --body "$MERGED_FINDINGS"' \
  "$SK/idd-verify/SKILL.md"
refute_output_grep "idd-close: raw closing-comment capture gone" \
  'CLOSING_COMMENT_URL=$(gh issue comment $NUMBER --repo $GITHUB_REPO --body "$CLOSING_COMMENT")' \
  "$SK/idd-close/SKILL.md"
refute_output_grep "idd-update: raw body edit gone" \
  'gh issue edit $NUMBER --repo $GITHUB_REPO --body "$UPDATED_BODY"' \
  "$SK/idd-update/SKILL.md"

# ── level resolution is cited, not re-invented per skill ──
for sk in idd-comment idd-diagnose idd-plan idd-implement idd-verify idd-close idd-update; do
  assert_output_grep "$sk: cites privacy-scrubbing rule for \$SCRUB_LEVEL" "privacy-scrubbing" "$SK/$sk/SKILL.md"
done

# ── #483: the follow-up filing procedure (IC_R011) files through the wrapper ──
# references/ic-r011-checkpoint.md is the creation procedure that idd-diagnose, idd-plan, idd-implement, idd-issue
# and idd-verify follow for follow-up issues. Its Section 1.2 command was a raw `gh issue create`, so a follow-up
# filed by the book skipped the attestation gate and the mechanical nets.
IC="$PLUGIN_ROOT/references/ic-r011-checkpoint.md"
# The fenced block under the 1.2 heading, without comment lines.
IC_CMD="$HERE/.ic-r011-cmd.$$"
trap 'rm -f "$IC_CMD"' EXIT
awk '
  /^### 1\.3 / { exit }
  /^### 1\.2 / { insec = 1; next }
  insec && /^```/ { fenced = !fenced; next }
  insec && fenced && $0 !~ /^[[:space:]]*#/ { print }
' "$IC" > "$IC_CMD"
assert_output_grep "ic-r011 §1.2: the filing command is found" "create" "$IC_CMD"
assert_output_grep "ic-r011 §1.2: files via gh-egress.sh create" 'scripts/gh-egress.sh" create' "$IC_CMD"
assert_output_grep "ic-r011 §1.2: carries a scrub attestation" '--scrub-attested "$SCRUB_LEVEL"' "$IC_CMD"
refute_output_grep "ic-r011 §1.2: the raw gh issue create call is gone" "gh issue create" "$IC_CMD"
assert_output_grep "ic-r011 §1.2: asks for the P3 follow-up labels" '--label confidence:confirmed --label priority:P3' "$IC_CMD"
assert_output_grep "ic-r011 §1.2: cites the privacy-scrubbing rule for \$SCRUB_LEVEL" "rules/privacy-scrubbing.md" "$IC"
refute_output_grep "ic-r011 §1.1: the procedure no longer loops raw gh issue create" 'Loop `gh issue create`' "$IC"
assert_output_grep "ic-r011 §1.1: the procedure loops gh-egress.sh create" 'Loop `gh-egress.sh create`' "$IC"
assert_output_grep "ic-r011 §4.2: a follow-up that was not filed leaves an audit line" "Not filed: {title}" "$IC"
# The wrapper has to accept the verb the procedure now names.
assert_output_grep "gh-egress.sh documents the create verb" "gh-egress.sh <create|" "$PLUGIN_ROOT/scripts/gh-egress.sh"

# ── #427: the four writes #226 never reached ──
# spec-example: gh-egress-call-sites / the four writes that went around the wrapper
for sk in idd-plan idd-clarify idd-all-chain; do
  assert_output_grep "$sk: routes egress via gh-egress.sh (#427)" "gh-egress.sh" "$SK/$sk/SKILL.md"
  assert_output_grep "$sk: carries a scrub attestation (#427)"    "--scrub-attested" "$SK/$sk/SKILL.md"
done
for sk in idd-clarify idd-all-chain; do
  assert_output_grep "$sk: cites privacy-scrubbing rule for \$SCRUB_LEVEL" "privacy-scrubbing" "$SK/$sk/SKILL.md"
done
for sk in idd-plan idd-clarify idd-close idd-all-chain; do
  assert_output_grep "$sk: Step 0 has a privacy_scrub_gate task (#427)" 'TaskCreate(name="privacy_scrub_gate"' "$SK/$sk/SKILL.md"
done
refute_output_grep "idd-plan: raw Implementation Plan comment gone" \
  'gh issue comment $NUMBER --repo $GITHUB_REPO --body "$IMPLEMENTATION_PLAN"' "$SK/idd-plan/SKILL.md"
refute_output_grep "idd-clarify: raw body edit gone" \
  'gh issue edit "$NUMBER" --repo "$GITHUB_REPO" --body "$NEW_BODY"' "$SK/idd-clarify/SKILL.md"
refute_output_grep "idd-clarify: the write is not piped into tail (a refusal would read as success)" \
  '--scrub-attested "$SCRUB_LEVEL" 2>&1 | tail' "$SK/idd-clarify/SKILL.md"
refute_output_grep "idd-close: raw residue follow-up create gone" \
  'NEW_ISSUE_URL=$(gh issue create --repo "$GITHUB_REPO"' "$SK/idd-close/SKILL.md"
assert_output_grep "idd-close: the residue follow-up is filed via gh-egress.sh create" \
  'NEW_ISSUE_URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" create --repo "$GITHUB_REPO"' "$SK/idd-close/SKILL.md"
assert_output_grep "idd-close: a residue follow-up that was not filed is not recorded as filed" "Not filed: " "$SK/idd-close/SKILL.md"
refute_output_grep "idd-all-chain: raw root-body edit gone" \
  'gh issue edit "$ROOT_ISSUE" -R "$GITHUB_REPO" --body "$NEW_BODY"' "$SK/idd-all-chain/SKILL.md"
assert_output_grep "idd-all-chain: a body that could not be read is not overwritten" 'audit not written' "$SK/idd-all-chain/SKILL.md"

# ── #832: a pull request's title and body go through the wrapper too ──
# spec-example: gh-egress-call-sites / the pull request writes that went around the wrapper
REFS="$PLUGIN_ROOT/references"
for f in "$SK/idd-implement/SKILL.md" "$SK/idd-all-chain/SKILL.md" "$REFS/pr-flow.md"; do
  n="${f#"$PLUGIN_ROOT"/}"
  assert_output_grep "$n: the pull request is opened through gh-egress.sh pr-create" 'scripts/gh-egress.sh" pr-create ' "$f"
  refute_output_grep "$n: no raw gh pr create with a body is left" 'gh pr create --title "$PR_TITLE" --body "$PR_BODY"' "$f"
done
refute_output_grep "idd-all-chain: the raw cluster pull request line is gone" 'PR_URL=$(gh pr create -R "$GITHUB_REPO"' "$SK/idd-all-chain/SKILL.md"
P5="$(awk '/^### Phase 5: /{on=1} /^### Phase 5c/{on=0} on' "$SK/idd-all/SKILL.md")"
assert_grep "idd-all Phase 5: a new pull request is opened through pr-create" 'scripts/gh-egress.sh" pr-create ' "$P5"
assert_grep "idd-all Phase 5: an open one is refreshed through pr-edit" 'scripts/gh-egress.sh" pr-edit ' "$P5"
assert_grep "idd-all Phase 5: the text of a rest issue is checked before close-stage.py opens the pull request" 'scripts/gh-egress.sh" check ' "$P5"
refute_grep "idd-all Phase 5: no raw POST or PATCH to the pulls endpoint is left" '-X P' "$(printf '%s\n' "$P5" | grep '/pulls')"
assert_grep "idd-all Phase 5: the privacy level is resolved in the block that sends" 'SCRUB_LEVEL=enforce' "$P5"
assert_grep "idd-all Phase 5: a refusal of the wrapper is told apart from a failure of gh" '10 or more' "$P5"

# ── #483 / #427: no body-carrying write in any skill's code block goes around the wrapper ──
# spec-example: gh-egress-call-sites / which writes the call-site scan reports
# The list above names skills one by one; the writes it never named (idd-plan, idd-clarify, idd-close's residue
# follow-up, idd-all-chain, the PR-mode master comment) stayed raw and no test turned red. The scan reads every
# skill, reference and rule, so a write added later is caught without a new line here.
# spectra-scenario: privacy-scrubbing-gate / a skill is about to post
SCAN="$PLUGIN_ROOT/scripts/egress-callsites.py"
SCAN_OUT="$(python3 "$SCAN" 2>&1)"; SCAN_RC=$?
assert_eq "no raw body-carrying write in the shipped skills, references and rules" "0:" "$SCAN_RC:$SCAN_OUT"

FX="$(mktemp -d "${TMPDIR:-/tmp}/idd-egress-scan-XXXXXX")" || exit 1
trap 'rm -f "$IC_CMD"; rm -rf "$FX"' EXIT
mkdir -p "$FX/skills/a" "$FX/references/sub" "$FX/rules"
B='```'
{
  printf 'Prose that names gh issue comment 5 --body x is not a command.\n\n%sbash\n' "$B"
  printf '# a comment line: gh issue create --title T\n'
  printf 'gh issue create --repo o/r --title T --body B\n'                                   # 5
  printf 'URL=$(gh issue comment 5 --repo o/r --body-file f)\n'                              # 6
  printf 'gh pr comment 7 --repo o/r --body B\n'                                             # 7
  printf 'gh issue edit 5 --repo o/r \\\n  --body "$NEW"\n'                                  # 8 (two lines)
  printf 'gh issue edit 5 -F file.md\n'                                                      # 10
  printf 'gh api -X PATCH "/repos/o/r/issues/comments/9" -f body="$B"\n'                     # 11
  printf 'gh api repos/o/r/issues/5/comments --input payload.json\n'                         # 12
  printf "gh api -X PATCH repos/o/r/issues/comments/9 --raw-field='body=x'\n"               # 13
  printf 'gh api repos/o/r/issues/5/comments --field=body=@f\n'                             # 14
  printf 'gh api repos/o/r/issues/5/comments "--raw-field=body=$B"\n'                       # 15
  printf 'gh api repos/o/r/issues/5/comments -fbody=x\n'                                    # 16
  printf 'gh api repos/o/r/issues/5 --raw-field=title=T\n'
  printf 'gh issue edit 5 --repo o/r --add-label bug\n'
  printf 'gh issue edit 5 --milestone M --add-assignee me\n'
  printf 'gh issue close 5 --reason completed\n'
  printf 'gh pr create --title T --body B\n'                                                 # 21 (#832)
  printf 'gh api repos/o/r/pulls -X POST -f title=T -F body=@f\n'                            # 22
  printf 'gh api repos/o/r/issues/5/labels -X POST -f "labels[]=bug"\n'
  printf 'gh api "repos/o/r/issues/5" --jq .body\n'
  printf 'bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" comment 5 --repo o/r --body B --scrub-attested warn\n'
  printf 'gh pr edit 7 --repo o/r --body-file f\n'                                           # 26
  printf 'gh pr edit 7 --title T2\n'                                                         # 27
  printf 'gh pr edit 7 --add-label bug\n'
  printf 'printf %%s "$B" | gh api "repos/o/r/pulls/7" -X PATCH -F body=@- >/dev/null\n'     # 29
  printf 'gh api repos/o/r/pulls/7 -X PATCH -f title=T\n'                                    # 30
  printf 'gh api repos/o/r/pulls/7 --input payload.json\n'                                   # 31
  printf 'gh api repos/o/r/pulls/7/merge -X PUT -f merge_method=squash -f commit_title=T\n'
  printf 'gh api "repos/o/r/pulls?state=open&head=o:b"\n'
  printf 'gh pr view 7 --json title,body\n'
  printf 'PR_URL=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" pr-create --repo o/r --title T --body B --base main --head b --scrub-attested warn)\n'
  printf '%s\n' "$B"
} > "$FX/skills/a/SKILL.md"
printf '~~~\ngh issue comment 1 --body x\n~~~\n' > "$FX/references/sub/deep.md"
printf '%s\ngh issue create --title T\n%s\n' "$B" "$B" > "$FX/rules/r.md"
FOUT="$(python3 "$SCAN" --root "$FX" 2>&1)"; FRC=$?
assert_eq "fixture: raw writes found → exit 1" 1 "$FRC"
assert_eq "fixture: the twenty raw writes and no other line" \
  "references/sub/deep.md:2 rules/r.md:2 skills/a/SKILL.md:5 skills/a/SKILL.md:6 skills/a/SKILL.md:7 skills/a/SKILL.md:8 skills/a/SKILL.md:10 skills/a/SKILL.md:11 skills/a/SKILL.md:12 skills/a/SKILL.md:13 skills/a/SKILL.md:14 skills/a/SKILL.md:15 skills/a/SKILL.md:16 skills/a/SKILL.md:21 skills/a/SKILL.md:22 skills/a/SKILL.md:26 skills/a/SKILL.md:27 skills/a/SKILL.md:29 skills/a/SKILL.md:30 skills/a/SKILL.md:31" \
  "$(printf '%s\n' "$FOUT" | sed -E 's/^([^:]+:[0-9]+):.*/\1/' | sort -t: -k1,1 -k2,2n | tr '\n' ' ' | sed 's/ $//')"
python3 "$SCAN" --root "$FX/nowhere" >/dev/null 2>&1; assert_eq "a root with no skills directory is a usage error (exit 2)" 2 $?
python3 "$SCAN" --bogus >/dev/null 2>&1; assert_eq "an unknown argument is a usage error (exit 2)" 2 $?

# ── #427: two blocks, run as written ──
# spec-example: gh-egress-call-sites / what the two audit blocks do with a failed read and a failed write
fence_after() { # file, text of a heading: the first bash block below it
  awk -v h="$2" 'index($0, h) && !on { on = 1; next } on && /^```bash/ { f = 1; next } f && /^```/ { exit } f { print }' "$1"
}
RUN="$FX/run"; mkdir -p "$RUN/bin" "$RUN/plugin/scripts"
cp "$PLUGIN_ROOT/scripts/issue-body.py" "$RUN/plugin/scripts/"   # the chain audit composes the body with it (#802)
cat > "$RUN/plugin/scripts/gh-egress.sh" <<'STUB'
printf '%s\n' "$*" >> "$RUN/egress.log"; while [ $# -gt 0 ]; do [ "$1" = --body ] && printf '%s' "$2" > "$RUN/sent"; [ "$1" = --body-file ] && cat "$2" > "$RUN/sent"; shift; done
exit "${EGRESS_RC:-0}"
STUB
# #363: Step 4.6 asks whether the user may write to the repository (scripts/target-place.py access); here they may
ln -s "$PLUGIN_ROOT/scripts/target-place.py" "$RUN/plugin/scripts/target-place.py"; ln -s "$PLUGIN_ROOT/scripts/clarity-rows.py" "$RUN/plugin/scripts/clarity-rows.py"; ln -s "$PLUGIN_ROOT/scripts/lib" "$RUN/plugin/scripts/lib"; ln -s "$PLUGIN_ROOT/scripts/idd-edit-helper.py" "$RUN/plugin/scripts/idd-edit-helper.py"
printf '#!/usr/bin/env bash\n[ "$1 $2" = "api repos/o/r" ] && { echo "{\\"permissions\\":{\\"push\\":true}}"; exit 0; }\n[ "${GH_RC:-0}" = 0 ] || { echo "{\"message\":\"Server Error\"}"; echo "HTTP 502 (stub)" >&2; exit 1; }\ncat "$RUN/body"\n' > "$RUN/gh.stub"
install -m 755 "$RUN/gh.stub" "$RUN/bin/gh" || exit 1
export RUN
block() { # block file, then VAR=value …: run it as one Bash call
  local b="$1"; shift; rm -f "$RUN/egress.log" "$RUN/sent"
  env PATH="$RUN/bin:$PATH" CLAUDE_PLUGIN_ROOT="$RUN/plugin" GITHUB_REPO=o/r SCRUB_LEVEL=warn TMPDIR="$RUN" "$@" bash "$b" > "$RUN/out" 2> "$RUN/err"; BRC=$?
}
fence_after "$SK/idd-diagnose/SKILL.md" '#### E. Audit trail PATCH' | sed 's/^COMMENT_ID=<.*/COMMENT_ID=9/' > "$RUN/diag.sh"
fence_after "$SK/idd-all-chain/SKILL.md" '##### proceed-anyway audit trail PATCH (bash)' > "$RUN/chain.sh"
printf 'the diagnosis\n' > "$RUN/body"
block "$RUN/diag.sh"
assert_eq "idd-diagnose audit: written, exit 0" 0 "$BRC"
assert_output_grep "idd-diagnose audit: the comment keeps its text" "the diagnosis" "$RUN/sent"
refute_output_grep "idd-diagnose audit: a comment without a mention attests none" "--mention-attested" "$RUN/egress.log"
# spectra-scenario: routing-vagueness-layer / Untriggered case still records scores / what the section says
SCORED=(V1=5 V4=4 V1_REASONING=r1 V4_REASONING=r4 max_score=5 USER_CHOICE="clarify now" EFFECT_DESCRIPTION="clarification appended to issue body")
section() { sed -n '/^### Vagueness Pre-check$/,$p' "$RUN/sent" | sed 's/\*\*//g' | grep '^- ' | paste -sd '|' -; }
block "$RUN/diag.sh" "${SCORED[@]}" trigger=true
assert_eq "idd-diagnose audit: triggered: the scores, the choice and the effect" \
  "- V1: 5 — r1|- V4: 4 — r4|- Triggered: yes (max=5)|- User choice: clarify now|- Effect: clarification appended to issue body" "$(section)"
block "$RUN/diag.sh" "${SCORED[@]}" V1=2 V4=3 trigger=false
assert_eq "idd-diagnose audit: not triggered: the scores all the same" "- V1: 2 — r1|- V4: 3 — r4|- Triggered: no — both axes ≤ 3" "$(section)"
printf 'the diagnosis, see @alice and @bob-2\n' > "$RUN/body"; block "$RUN/diag.sh" V1_REASONING='as @carol says'
assert_output_grep "idd-diagnose audit: the logins of the posted Diagnosis are attested, one the audit adds is not (#350)" "--mention-attested=alice,bob-2" "$RUN/egress.log"
assert_eq "idd-diagnose audit: ... and no other" "" "$(grep -o -- '--mention-attested=.*carol' "$RUN/egress.log")"
printf 'the diagnosis\n' > "$RUN/body"
block "$RUN/diag.sh" EGRESS_RC=10
assert_eq "idd-diagnose audit: the wrapper's refusal is the block's exit status" 10 "$BRC"
assert_output_grep "idd-diagnose audit: ...and stderr says so" "10" "$RUN/err"
assert_eq "idd-diagnose audit: ...and no scratch file is left" "" "$(ls "$RUN" | grep '^idd-diagnose-patch-')"
# spec-example: gh-egress-call-sites / a body that could not be read is not written back
block "$RUN/diag.sh" GH_RC=1
assert_eq "idd-diagnose audit: a comment that could not be read, exit 1 (#833)" 1 "$BRC"
refute "idd-diagnose audit: ...the Diagnosis is not overwritten" test -e "$RUN/egress.log"
assert_output_grep "idd-diagnose audit: ...and one line says so" "讀不到原本的留言" "$RUN/err"
assert_eq "idd-diagnose audit: ...and no scratch file is left" "" "$(ls "$RUN" | grep '^idd-diagnose-patch-')"
: > "$RUN/body"
block "$RUN/diag.sh"
assert_eq "idd-diagnose audit: an empty comment was read, exit 0" 0 "$BRC"
assert_output_grep "idd-diagnose audit: ...and gets the audit" "Vagueness Pre-check" "$RUN/sent"
# #352: the sections of a Diagnosis are in a fold; the audit goes into it, also with the two lines a cloud session adds below
printf '## Diagnosis\n\n### 摘要\n\n- **原因**：x\n\n<details>\n<summary>完整診斷</summary>\n\n### Residue\n(none)\n\n</details>\n\n---\n_Generated by [x](https://example.com)_\n' > "$RUN/body"
block "$RUN/diag.sh" trigger=true V1=4
assert_eq "idd-diagnose audit: a folded Diagnosis, exit 0" 0 "$BRC"
assert_eq "idd-diagnose audit: ...the audit is the last section of the fold" \
  "### 摘要|<details>|### Residue|### Vagueness Pre-check|- **V1**: 4 — |</details>|---" "$(grep -E '^(###|</?details>|- \*\*V1|---)' "$RUN/sent" | paste -sd '|' -)"
# spectra-scenario: plain-summary / A later step leaves something to do / what the summary asks then
printf '## Diagnosis\n\n### 摘要\n\n- **要你做的事**：沒有\n\n<details>\n<summary>完整診斷</summary>\n\n### Residue\n(none)\n\n</details>\n' > "$RUN/body"
awk '{ print } /^fi$/ && !done { print "AUDIT_BLOCK=\"$AUDIT_BLOCK\"$REC"; done = 1 }' "$RUN/diag.sh" > "$RUN/diag-rec.sh"   # Step 3.4 F: the record goes behind the audit
block "$RUN/diag-rec.sh" trigger=true V1=5 REC=$'\n#### Layer V Deferred Record\n\n- **Reason**: unattended-auto-Step-3.4-layerV-deferred\n'
assert_eq "idd-diagnose audit: a deferred record, the last section of the fold, and the summary no longer says that there is nothing to do" \
  "0|### Vagueness Pre-check|#### Layer V Deferred Record|</details>|0" "$BRC|$(grep -E '^(### V|####|</d)' "$RUN/sent" | paste -sd '|' -)|$(grep -c '要你做的事\*\*：沒有' "$RUN/sent")"
block "$RUN/diag.sh" CLAUDE_PLUGIN_ROOT="$RUN/none"
assert_eq "idd-diagnose audit: a new text that could not be made, exit 1" 1 "$BRC"
refute "idd-diagnose audit: ...the Diagnosis is not overwritten" test -e "$RUN/egress.log"
assert_output_grep "idd-diagnose audit: ...and one line says so" "沒有組出新的內容" "$RUN/err"
# idd-issue Step 4.6: the placeholder of a failed clarify. Skill(...) is not shell: the stub line stands for its exit status.
fence_after "$SK/idd-issue/SKILL.md" '### Step 4.6: Clarity Surface' | sed 's/^  Skill(.*/  false/' > "$RUN/clar.sh"
printf 'the issue\n' > "$RUN/body"
block "$RUN/clar.sh" NEW_ISSUE_NUMBER=5
assert_output_grep "idd-issue Step 4.6: the body keeps its text" "the issue" "$RUN/sent"
assert_output_grep "idd-issue Step 4.6: ...and gains the placeholder" "Clarity Surface (deferred" "$RUN/sent"
printf '## 摘要\n\n- **要你做的事**：沒有\n\n<details>\n<summary>原文與細節</summary>\n\n## Problem\nx\n\n</details>\n' > "$RUN/body"
block "$RUN/clar.sh" NEW_ISSUE_NUMBER=5
assert_output_grep "idd-issue Step 4.6: ...which the summary asks a person to answer (#352)" "- **要你做的事**：回答下面 Clarity Surface 表裡還沒回答的問題" "$RUN/sent"
block "$RUN/clar.sh" NEW_ISSUE_NUMBER=5 GH_RC=1
refute "idd-issue Step 4.6: a body that could not be read is not overwritten" test -e "$RUN/egress.log"
assert_output_grep "idd-issue Step 4.6: ...and one line says so" "the placeholder was not written: the body of #5" "$RUN/err"
assert_eq "idd-issue Step 4.6: ...and the skill goes on" 0 "$BRC"
assert_output_grep "ic-r011: the audit PATCH reads first and stops when it cannot" "讀不到就不寫" "$IC"
: > "$RUN/body"
block "$RUN/chain.sh" ROOT_ISSUE=5
assert_output_grep "idd-all-chain audit: an issue with a title only gets the audit block" "diagnosis bypassed" "$RUN/sent"
block "$RUN/chain.sh" ROOT_ISSUE=5 GH_RC=1
refute "idd-all-chain audit: a body that could not be read is not overwritten" test -e "$RUN/egress.log"
assert_output_grep "idd-all-chain audit: ...and the line Phase 4 lists is printed" "proceed-anyway audit not written" "$RUN/err"
assert_eq "idd-all-chain audit: ...and the chain goes on" 0 "$BRC"
block "$RUN/chain.sh" ROOT_ISSUE=5 EGRESS_RC=11
assert_eq "idd-all-chain audit: a refused write does not stop the chain" 0 "$BRC"
assert_output_grep "idd-all-chain audit: ...and prints the line with the wrapper's status" "gh-egress exit 11" "$RUN/err"

# ── #881: the two follow-up creates carry only labels the repository has; run as written ──
# Both passed `confidence:confirmed` and `priority:P3` unchecked. In a repository without them (GitHub's default) the
# wrapper refuses the whole create, and the follow-up was not filed.
# spectra-scenario: idd-ic-r011-checkpoint / a repository without the two follow-up labels / the labels of a follow-up issue
FU="$FX/followup"; mkdir -p "$FU/bin" "$FU/plugin/scripts"
ln -s "$PLUGIN_ROOT/scripts/issue-labels.py" "$FU/plugin/scripts/issue-labels.py"
# gh: the REST lookup of one label. HAS_LABELS is what the repository has; the lookup of BAD_LABEL fails.
cat > "$FU/bin/gh" <<'STUB'
#!/usr/bin/env bash
case "$2" in repos/o/r/labels/*) ;; *) echo "stub gh: unexpected: $*" >&2; exit 2 ;; esac
n="${2#repos/o/r/labels/}"; n="${n//%3A/:}"
[ "$n" != "${BAD_LABEL:-}" ] || { echo "gh: Server Error (HTTP 502)" >&2; exit 1; }
case " $HAS_LABELS " in *" $n "*) printf '%s\n' "$n" ;; *) echo "gh: Not Found (HTTP 404)" >&2; exit 1 ;; esac
STUB
chmod 755 "$FU/bin/gh" || exit 1
# gh-egress.sh create: refuses a label the repository does not have, as the real one does; else one line per call
cat > "$FU/plugin/scripts/gh-egress.sh" <<'STUB'
got=""
while [ $# -gt 0 ]; do
  case "$1" in --label)
    IFS=, read -r -a parts <<< "$2"
    for l in "${parts[@]}"; do
      case " $HAS_LABELS " in *" $l "*) got="${got:+$got }$l" ;; *) echo "label '$l' not found" >&2; exit 14 ;; esac
    done ;;
  esac
  shift
done
printf '[%s]\n' "$got" >> "$FU/created"; echo "https://github.com/o/r/issues/9"
STUB
awk '
  /^### 1\.3 / { exit }
  /^### 1\.2 / { insec = 1; next }
  insec && /^```/ { fenced = !fenced; next }
  insec && fenced { print }
' "$IC" > "$FU/ic.sh"
fence_after "$SK/idd-close/SKILL.md" '#### File issues (if user picks `file`)' | sed 's/<type>/bug/' > "$FU/residue.sh"
export FU
followup() { # shell, block, HAS_LABELS, then VAR=value …: FUC = the labels of every issue created
  local sh="$1" b="$2" has="$3"; shift 3; rm -f "$FU/created"
  env PATH="$FU/bin:$PATH" CLAUDE_PLUGIN_ROOT="$FU/plugin" GITHUB_REPO=o/r SCRUB_LEVEL=warn HAS_LABELS="$has" type=bug \
    description=d NNN=5 NUMBER=5 BODY_WITH_SOURCE_LINK=b BODY_WITH_RESIDUE_QUOTE_AND_SOURCE_LINK=b selected_items=one \
    "$@" $sh "$FU/$b.sh" > "$FU/out" 2> "$FU/err"; FURC=$?
  FUC=$(tr '\n' ' ' < "$FU/created" 2>/dev/null)
}
for b in ic residue; do
  n="ic-r011 §1.2"; [ "$b" = ic ] || n="idd-close residue"
  for sh in bash /bin/bash "zsh -f"; do
    command -v "${sh%% *}" >/dev/null 2>&1 || { echo "  - $n: no ${sh%% *} here, not run"; continue; }
    followup "$sh" "$b" "bug enhancement"
    assert_eq "$n ($sh): a default repository gets the issue, with the label it has" "0:[bug] " "$FURC:$FUC"
    assert_output_grep "$n ($sh): ...and stderr names confidence:confirmed" "has no label 'confidence:confirmed'" "$FU/err"
    assert_output_grep "$n ($sh): ...and stderr names priority:P3" "has no label 'priority:P3'" "$FU/err"
    followup "$sh" "$b" "bug confidence:confirmed priority:P3"
    assert_eq "$n ($sh): a repository with all three gets all three" "0:[bug confidence:confirmed priority:P3] " "$FURC:$FUC"
    refute_output_grep "$n ($sh): ...and stderr says nothing about labels" "⚠ label" "$FU/err"
    followup "$sh" "$b" ""
    assert_eq "$n ($sh): a repository with none of them gets the issue without a label" "0:[] " "$FURC:$FUC"
    assert_output_grep "$n ($sh): ...and stderr names the type's label too" "has no label 'bug'" "$FU/err"
  done
  followup bash "$b" "bug confidence:confirmed priority:P3" BAD_LABEL=priority:P3
  assert_eq "$n: a lookup that fails leaves that label out" "0:[bug confidence:confirmed] " "$FURC:$FUC"
  assert_output_grep "$n: ...and stderr says that the lookup failed" "the lookup of 'priority:P3' in o/r failed" "$FU/err"
  mv "$FU/plugin/scripts/issue-labels.py" "$FU/away"
  followup bash "$b" "bug confidence:confirmed priority:P3"
  assert_eq "$n: without issue-labels.py the issue is created without labels" "0:[] " "$FURC:$FUC"
  assert_output_grep "$n: ...and stderr says so" "labels could not be checked" "$FU/err"
  mv "$FU/away" "$FU/plugin/scripts/issue-labels.py"
done
followup bash residue "bug enhancement" selected_items="one two"
assert_eq "idd-close residue: two items are two issues, neither with a label of the other" "[bug] [bug] " "$FUC"

refute_output_grep "idd-verify: the PR-mode master comment is not piped into tail" \
  'master.md" 2>&1 | tail -1' "$SK/idd-verify/SKILL.md"

# #483 (2): unattended, a post that needs a person is not sent, and the run says so at the end
PS="$PLUGIN_ROOT/rules/privacy-scrubbing.md"; UC="$PLUGIN_ROOT/references/unattended-contract.md"
assert_output_grep "privacy-scrubbing: unattended, a post that needs a person is not sent" "references/unattended-contract.md" "$PS"
assert_output_grep "unattended-contract: the section exists" "## Not sent" "$UC"
assert_output_grep "unattended-contract: the cases are a closed list" "只有這兩種，不得依性質相似類推" "$UC"
assert_output_grep "unattended-contract: names the helper that records the line" "record_not_sent" "$UC"
assert_output_grep "idd-all: the final report lists what was not sent" 'list_not_sent "$CWD"' "$SK/idd-all/SKILL.md"

# ── the policy, the level and the multi-finding dispatch (written when the first change was archived, #433) ──
# spectra-scenario: privacy-scrubbing-gate / policy rule exists as a sibling rule
for n in "**ENFORCE**" "**WARN**" "**LIGHT**" "redaction diff" "sanitize_source_label"; do assert_output_grep "privacy-scrubbing.md holds $n" "$n" "$PS"; done
# spectra-scenario: privacy-scrubbing-gate / the level of a repository
LEVEL="$(awk '/^```bash$/{b=1; buf=""; next} b && /^```$/{b=0; if (buf ~ /SCRUB_LEVEL="enforce" ;;/) {printf "%s", buf; exit} next} b {buf = buf $0 "\n"}' "$SK/idd-issue/SKILL.md")"
lv() { GITHUB_REPO=o/r RJSON="$1" bash -c 'gh() { printf "%s" "$RJSON"; }; unset SCRUB_LEVEL
'"$LEVEL"'
printf "%s" "$SCRUB_LEVEL"'; }
assert_eq "one's own public repository" warn "$(lv '{"viewerPermission": "ADMIN", "isPrivate": false}')"
assert_eq "one's own private repository" light "$(lv '{"viewerPermission": "WRITE", "isPrivate": true}')"
assert_eq "somebody else's" enforce "$(lv '{"viewerPermission": "READ", "isPrivate": false}')"
assert_eq "the repository could not be read" enforce "$(lv '')"
# spectra-scenario: idd-issue-multi-finding-source / Each dispatch action routes through the egress gate
ST4="$(sed -n '/^\*\*Gate-block within warn-continue/,/^$/p' "$SK/idd-issue/SKILL.md")"
for v in create comment edit; do assert_output_grep "Stage 4: $v goes through the wrapper" "| \`$v\` | \`bash \"\${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh\" $v " "$SK/idd-issue/SKILL.md"; done
assert_grep "Stage 4: a refused action does not stop the others" "不 abort" "$(printf '%s' "$ST4" | tr -d '*')"

print_summary "gh-egress-rollout (#226)"

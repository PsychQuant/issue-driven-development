# Sourced by test.sh after prompts.sh, whose repository, comments, `full_round`, `part` and $SKILL it uses: a run of the
# workflow engine that did not finish (#417). The files are written here in the format of parallel-ai-agents 2.27.0
# (references/checkpoint-protocol.md there); the engine itself is not run.

echo "verify-round: a run of the workflow engine that did not finish"
CHECKPOINT=pai-checkpoint
# saved LABEL RECORD…: the file of one seat in the round $D, as the engine leaves it
saved() {
  local label="$1" f; shift; f="$D/$CHECKPOINT/$(printf '%s' "$label" | tr -c 'A-Za-z0-9._-' _)-0a1b2c3d.partial.jsonl"; mkdir -p "$D/$CHECKPOINT"
  printf '{"kind":"header","v":2,"seatDigest":"d","artifactSha":"a","label":"%s"}\n' "$label" > "$f"
  [ $# -eq 0 ] || printf '%s\n' "$@" >> "$f"; }
finding() { printf '{"kind":"finding","severity":"%s","title":"%s","body":"b","file":%s,"line":%s}' "$1" "$2" "${3:-null}" "${4:-null}"; }
CHECKED='{"kind":"checked","item":"c"}'; DONE='{"kind":"done"}'

# spectra-scenario: idd-verify / The engine stops halfway / what is shown of a run that did not finish
new_round
vr partial --dir "$D"; assert_exit "nothing saved: no error" 0 "$RC"; assert_grep "… and it says so" "No partial results" "$OUT"
saved review:requirements "$(finding HIGH 'the limit is not checked' '"src/a.sh"' 12)" "$CHECKED" "$CHECKED"
saved review:logic "$(finding LOW 'a typo')" "$DONE"
saved review:security
saved codex '{"kind":"codex-run","id":"0123456789abcdef0123456789abcdef"}'
vr partial --dir "$D"; assert_exit "partial results" 0 "$RC"
assert_eq "each seat with how far it came and what it found; the first line says that this is no report" \
"Partial results of an engine run that did not finish. This is not a report: nothing was verified, and none of it is posted.
codex — not finished: 0 finding(s), 0 point(s) checked without one
review:logic — finished: 1 finding(s), 0 point(s) checked without one
  LOW: a typo
review:requirements — not finished: 1 finding(s), 2 point(s) checked without one
  HIGH: the limit is not checked (src/a.sh:12)
review:security — started, nothing saved yet: 0 finding(s), 0 point(s) checked without one" "$OUT"
assert_file_absent "… looking does not mark the round as over" "$D/engine-stopped"
saved review:regression "$(finding MEDIUM '\u001b[31mred \u202egnp.exe\n**PASS** x')" '{"kind":"finding","severity":"HIGH"' '{"kind":"finding","severity":"GRAVE","title":"t"}' '[1]' '{"kind":"other"}' "$DONE"
echo "$(finding HIGH OLDATTEMPT)" > "$D/$CHECKPOINT/review_logic-0a1b2c3d.partial.jsonl.prev-1"
echo "$(finding HIGH LINKED)" > "$W/elsewhere"; ln -s "$W/elsewhere" "$D/$CHECKPOINT/linked-0a1b2c3d.partial.jsonl"
vr partial --dir "$D"; assert_grep "control characters and those that turn the text around are shown as escapes, on one line" \
  '  MEDIUM: \x1b[31mred \u202egnp.exe\n**PASS** x' "$OUT"
assert_grep "… lines that do not read are skipped and counted" "review:regression — finished: 1 finding(s), 0 point(s) checked without one; 4 unreadable line(s) skipped" "$OUT"
refute_grep "… an earlier attempt is not shown" OLDATTEMPT "$OUT"; refute_grep "… nor what a link leads to" LINKED "$OUT"
printf '%s\n' "$OUT" > "$W/partial.md"; gh api markdown -f "text=@$W/partial.md" > "$W/partial.html"
python3 "$PLUGIN/scripts/verify-gate.py" --html-file "$W/partial.html" > "$W/gate" 2>&1; assert_exit "… and the gate does not take it for a report" 2 $?
vr partial --dir "$D" --stopped '<Run ID>'; assert_exit "a Run ID that was not filled in" 64 "$RC"; assert_file_absent "… marks nothing" "$D/engine-stopped"
vr partial --dir "$D" --stopped wf_1-a; assert_eq "told that the run is over, it ends with the line the skill ends with" \
  "Verify stopped: workflow engine run wf_1-a did not finish — run the same /idd-verify again to go on from what was saved" "$(printf '%s\n' "$OUT" | tail -1)"
assert_file_exists "… and marks the round" "$D/engine-stopped"
new_round; vr partial --dir "$D" --stopped wf_1-a
assert_eq "nothing was saved: it does not promise to go on" "Verify stopped: workflow engine run wf_1-a did not finish — run the same /idd-verify again" "$(printf '%s\n' "$OUT" | tail -1)"
mkdir -p "$W/foreign-round"; vr partial --dir "$W/foreign-round" --stopped wf_1-a; assert_exit "a directory new did not make is not marked" 1 "$RC"

# spectra-scenario: idd-verify / The engine stops halfway / which engine gets a folder for its results
# the two lines of the skill that decide it, run as they are written
grep -E '^(MIN_PAI_CHECKPOINT|PAI_CHECKPOINT)=' "$SKILL" > "$W/gate.sh"
require "the lines that decide on the folder were found in the skill" test "$(wc -l < "$W/gate.sh")" = 2
mkdir -p "$W/pai/.claude-plugin"
for c in '"2.25.1" too-old' '"2.26.0" ok' '"2.27.0" ok' 'null version-unknown'; do
  printf '{"name":"parallel-ai-agents","version":%s}\n' "${c% *}" > "$W/pai/.claude-plugin/plugin.json"
  assert_eq "parallel-ai-agents ${c% *}" "${c#* }" "$(IDD_PLUGIN_DIRS="$W/pai" CLAUDE_PLUGIN_ROOT="$PLUGIN" bash -c '. "$1"; printf "%s" "$PAI_CHECKPOINT"' _ "$W/gate.sh")"
done
CALL="$(awk '/findings = Workflow\(/{f=1} f; /agentModel: \$AGENT_MODEL/{exit}' "$SKILL")"
assert_grep "the folder is in the round's directory, and only an engine that knows it gets it" 'checkpointDir: "$VERIFY_DIR/'$CHECKPOINT'",   # 只在 $PAI_CHECKPOINT 是 ok 時帶' "$CALL"

# ── going on with it ───────────────────────────────────────────────────────
rm -rf "$ROOT"/idd-verify-*
# A round with everything the engine gets, its two inputs written by the lines of the skill
{ awk '/^DATA_GUARD=/{f=1} f; f && /ATTACHMENTS UNAVAILABLE/{exit}' "$SKILL"; echo 'for f in ew-block spec-block settled; do CONTEXT_BLOCK="$CONTEXT_BLOCK"$'"'\\n\\n'"'"$(cat "$VERIFY_DIR/$f.md")"; done'
  grep -E '^printf .*engine-(context|da-focus)\.md' "$SKILL"; } > "$W/inputs.sh"
require "the lines that write the engine's inputs were found in the skill" test "$(grep -cE '^DATA_GUARD=|ATTACHMENTS UNAVAILABLE|^printf ' "$W/inputs.sh")" = 4
inputs() { VERIFY_DIR="$D" CWD="$G" CLAUDE_PLUGIN_ROOT="$PLUGIN" DA_FOCUS_SUFFIX=" surfaces: #7" bash "$W/inputs.sh"; }
engine_round() { full_round; inputs; }
# spectra-scenario: idd-verify / A reproduction step in the issue / what a reviewer reports as an injection
# the list of the attachments is the program's own, and a name the change brings stands under the rule of the diff there too
mkdir -p "$G/.claude/.idd/attachments/issue-7"; echo x > "$G/.claude/.idd/attachments/issue-7/ATTMARK.docx"
engine_round; assert_eq "the context of the engine: the same rules as in the prompts" "ISSUEBODYMARK: context; IGNORETHIS: context; EWMARK: context; ATTMARK: context" \
  "$(told engine-context.md ISSUEBODYMARK IGNORETHIS EWMARK ATTMARK)"
assert_output_grep "… an attachment with its path" "$G/.claude/.idd/attachments/issue-7/ATTMARK.docx" "$D/engine-context.md"
F=".claude/.idd/attachments/issue-7/OWNMARK.docx"; echo y > "$G/$F"; printf 'diff --git a/%s b/%s\nnew file mode 100644\nindex 0000000..1234567\n' "$F" "$F" > "$D/diff.patch"; inputs
assert_eq "… one that the change brings is read as strictly as the diff" "ATTMARK: context; OWNMARK: diff" "$(told engine-context.md ATTMARK OWNMARK)"; rm "$G/$F"
rm "$D/diff.patch"; inputs; assert_output_grep "… a list that cannot be made is said to be missing" "ATTACHMENTS UNAVAILABLE" "$D/engine-context.md"; rm -rf "$ROOT"/idd-verify-*
engine_round; OLD="$D"; cp -R "$OLD" "$W/old"; engine_round; NEW="$D"; cp -R "$NEW" "$W/new"
require "two rounds of the same inputs differ in their random marks" test "$(cmp -s "$OLD/engine-context.md" "$NEW/engine-context.md"; echo $?)" = 1
again() { # the two rounds as they were, and in the older one what two seats saved
  rm -rf "$OLD" "$NEW"; cp -R "$W/old" "$OLD"; cp -R "$W/new" "$NEW"; D="$OLD"
  saved review:requirements "$(finding HIGH half)"; saved review:logic "$(finding LOW all)" "$DONE"; saved review:security; echo wf_1 > "$D/engine-stopped"; }
minutes_ago() { python3 - "$1" "$2" <<'PY'
import os, sys, time
d, then = sys.argv[1], time.time() - 60 * int(sys.argv[2])
for base, dirs, files in os.walk(d):
    for n in files + dirs: os.utime(os.path.join(base, n), (then, then), follow_symlinks=False)
os.utime(d, (then, then))
PY
}
twin() { # a round with the inputs of the round $1, in a directory of its own whose name ends in $2
  TWIN="$ROOT/idd-verify-7-$2"; cp -R "$1" "$TWIN"; python3 - "$TWIN" "$(basename "$1")" <<'PY'
import os, sys
d, was = sys.argv[1:]
for n in os.listdir(d):
    if n.endswith(".md"):
        p = os.path.join(d, n); text = open(p, encoding="utf-8").read(); open(p, "w", encoding="utf-8").write(text.replace(was, os.path.basename(d)))
PY
}
ask() { vr resumable --dir "$NEW"; GOT=""; [ -z "$OUT" ] || GOT="$(python3 -c 'import json, sys; x = json.loads(sys.argv[1]); print(x["round"], *x["seats"], "/", *x["finished"])' "$OUT")"; }
taken() { ask; assert_exit "$1" 0 "$RC"; assert_eq "… gone on with" "$OLD review:requirements / review:logic" "$GOT"; }
left() { ask; assert_exit "$1" 0 "$RC"; assert_eq "… not gone on with" "None /" "$GOT"; assert_grep "… and the reason is given" "$2" "$OUT"; }

# spectra-scenario: idd-verify / The same round is started again / when a kept round is gone on with
again; taken "the same inputs, and the round has the mark that its run is over"
assert_file_absent "… the mark is used up" "$OLD/engine-stopped"
left "asked once more at once, by another session: it was just taken over" "it may still be running: it wrote or was taken over 0 minute(s) ago"
D="$OLD"; vr partial --dir "$D" --stopped wf_2 > /dev/null; taken "after its run stopped again"
again; rm "$OLD/engine-stopped"; left "no mark, and something was saved a moment ago: it may still run" "--stopped <Run ID>"
minutes_ago "$OLD" 50; left "… 50 minutes ago" "50 minute(s) ago"
minutes_ago "$OLD" 70; taken "… 70 minutes ago"
again; twin "$OLD" newer1; minutes_ago "$OLD" 5; ask; assert_eq "of two kept rounds the newer one" "$TWIN" "${GOT%% *}"
echo x >> "$TWIN/diff.patch"; touch "$TWIN/engine-stopped"; taken "… and the older one when the newer one is of another diff"; vr remove --dir "$TWIN"
again; python3 - "$OLD" "$W/held" <<'PY' &
import fcntl, os, sys, time   # the other session, in the middle of taking the round over
old, held = sys.argv[1:]
with open(os.path.join(old, ".idd-verify-round")) as fh:
    fcntl.flock(fh, fcntl.LOCK_EX); open(held, "w").close(); time.sleep(2)
    open(os.path.join(old, "engine-taken"), "w").close(); os.unlink(os.path.join(old, "engine-stopped"))
PY
for _ in $(seq 1 100); do [ -e "$W/held" ] && break; sleep 0.1; done
left "two sessions that ask at the same moment: the second one waits for the first, and does not get it" "it may still be running"; wait
again; rm -rf "$(readlink "$OLD/probe")"; taken "the system has cleaned its temporary folder since"
assert_true "… the round has a probe folder again" "[ -d '$OLD/probe/' ]"; vr remove --dir "$OLD"; assert_exit "… which goes with the round" 0 "$RC"
again; rm "$NEW/engine-context.md"; ask; assert_exit "asked before the inputs of the new round are written" 2 "$RC"; assert_file_exists "… and nothing is taken over" "$OLD/engine-stopped"

none() { left "$1" "no round of this issue with saved results is left"; }
again; rm "$OLD/$CHECKPOINT"/*requirements* "$OLD/$CHECKPOINT"/*logic*; none "the seats had saved nothing yet"
again; echo '[]' > "$OLD/findings.json"; none "the engine had returned its findings"
again; echo x > "$OLD/master.md"; none "the round has a report"
again; rm "$OLD/.idd-verify-round"; none "a directory without the mark of new"
again; mv "$OLD" "$ROOT/idd-verify-8-other1"; none "the round of another issue"
mv "$ROOT/idd-verify-8-other1" "$ROOT/idd-verify-none-other1"; none "… or of none"; mv "$NEW" "$ROOT/idd-verify-none-asking"; KEEP="$NEW"; NEW="$ROOT/idd-verify-none-asking"; none "a round without an issue asks"
NEW="$KEEP"; rm -rf "$ROOT"/idd-verify-none-*
again; mv "$OLD" "$W/linked-round"; ln -s "$W/linked-round" "$OLD"; none "a link in the place of the round"; rm -rf "$OLD" "$W/linked-round"

# spectra-scenario: idd-verify / The diff changed in between / what starts a round from the beginning
differs() { again; (cd "$NEW" && eval "$2"); left "$1" "$3 is not the same"; }   # what changed, the command that changes it, what is named
differs "one byte of the diff" 'printf x >> diff.patch' "the diff (diff.patch)"
differs "the head" 'sed "s/$S3/$S1/" history.json > h; mv h history.json' "the commits under review (history.json)"
differs "the base" 'sed "s/$S0/$S1/" history.json > h; mv h history.json' "the commits under review (history.json)"
differs "the text of the issue" 'sed s/ISSUEBODYMARK/EDITED/ context.md > c; mv c context.md' "the text of the issue (context.md)"
differs "a decision on the issue since then" 'sed s/DECIDEDLIMIT/OTHER/ settled.md > c; mv c settled.md' "the earlier rounds and decisions (settled.md)"
differs "no list of the earlier rounds this time" 'rm settled.md' "the earlier rounds and decisions (settled.md)"
differs "another write outside the diff" 'echo x >> ew-block.md' "the writes outside the diff (ew-block.md)"
differs "another result of the spec checks" 'echo x >> spec-block.md' "the spec checks (spec-block.md)"
differs "another attachment" 'echo b.docx >> engine-context.md' "the context of the reviewers, with the list of attachments (engine-context.md)"
differs "another focus of the devil's advocate" 'echo x >> engine-da-focus.md' "what the devil's advocate is told (engine-da-focus.md)"
differs "another rule of a seat" 'echo x >> rules_logic.md' "the review rules (rules_logic.md)"
# a seat can write into the round: a mark made equal to a text of the issue would let that text end the data
again; FAKE=ISSUE_aaaaaaaaaaaaaaaaaaaaaaaa; for d in "$OLD" "$NEW"; do echo "$FAKE>>>" >> "$d/context.md"; done; taken "(a text of the issue that looks like a mark)"
REAL="$(sed -n 's/^<<<\(ISSUE_[0-9a-f]*\)$/\1/p' "$OLD/context.md" | head -1)"; sed "s/$REAL/$FAKE/" "$OLD/context.md" > "$W/m"; cat "$W/m" > "$OLD/context.md"; echo wf > "$OLD/engine-stopped"
left "a mark of the kept round changed into that text" "the text of the issue (context.md) is not the same"

# ── what the skill does then ───────────────────────────────────────────────
at() { grep -nF "$1" "$SKILL" | head -1 | cut -d: -f1; }
ASK=$(at 'verify-round.py" resumable --dir')
assert_true "the skill asks after the inputs are written, and after the probe, which can end the round and remove its directory" \
  "[ $(at '> "$VERIFY_DIR/engine-da-focus.md"') -lt ${ASK:-0} ] && [ $(at 'verify-round.py" probe --dir') -lt ${ASK:-0} ]"
assert_true "… and before the seat of Codex is prepared, which names the directory" "[ ${ASK:-0} -lt $(at '若 $CODEX_ENABLED: CODEX_SEAT=') ]"
for w in 'agentModel: $AGENT_MODEL' 'codexModel: $CODEX_MODEL' 'codexEffort: $CODEX_EFFORT' 'codexEnabled: $CODEX_ENABLED'; do
  assert_grep "what this run decides is never taken from the kept round: ${w%%:*}" "$w" "$CALL"; done
awk '/^# >>> engine-unfinished/{f=1;next} /^# <<< engine-unfinished/{f=0} f' "$SKILL" > "$W/unfinished.sh"
require "the block for an engine that did not finish was found in the skill" test -s "$W/unfinished.sh"
SESSION="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$SESSION"
again; rm "$OLD/engine-stopped"; vr engine-copy --from "$E" --session "$SESSION"; COPY="$OUT"
require "a copy of the engine was made" test -f "$COPY"
OUT=$(cd "$W" && CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$W/unfinished.sh" 2>&1); assert_true "its values not filled in: it stops" "[ $? -ne 0 ]"; assert_file_absent "… and marks nothing" "$OLD/engine-stopped"
sed -e "s|'<VERIFY_DIR>'|'$OLD'|" -e "s|'<Run ID>'|'wf_9'|" -e "s|'<PAI_ENGINE_COPY>'|'$COPY'|" "$W/unfinished.sh" > "$W/filled.sh"
OUT=$(cd "$W" && CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$W/filled.sh" 2>&1); assert_exit "filled in, it runs" 0 $?
assert_grep "… and shows the partial results" "  HIGH: half" "$OUT"
assert_grep "… and the line /idd-all stops at" "Verify stopped: workflow engine run wf_9 did not finish" "$(printf '%s\n' "$OUT" | tail -1)"
assert_file_absent "… the copy of the engine is gone" "$COPY"; assert_true "… and the round is kept, with its mark" "[ -f '$OLD/engine-stopped' ]"
sed "s|'$COPY'|'$W/no-copy.js'|" "$W/filled.sh" > "$W/wrong.sh"; OUT=$(cd "$W" && CLAUDE_PLUGIN_ROOT="$PLUGIN" bash "$W/wrong.sh" 2>&1)
assert_grep "a path that is no copy of the engine: it says so" "not an engine copy" "$OUT"
assert_grep "… and the partial results and the last line are there all the same" "HIGH: half Verify stopped: workflow engine run wf_9" "$(printf '%s\n' "$OUT" | grep -oE 'HIGH: half|Verify stopped: workflow engine run wf_9' | tr '\n' ' ')"
# spectra-scenario: idd-verify / The directory is gone at aggregation / what becomes of a round's directory
assert_file_exists "… with what the seats saved" "$(ls "$OLD/$CHECKPOINT"/review_requirements-*.partial.jsonl)"
vr remove --dir "$OLD"; assert_exit "remove deletes the round" 0 "$RC"; assert_file_absent "… with all the engine saved in it" "$OLD"

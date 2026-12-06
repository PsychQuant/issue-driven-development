## Why

The default branch added two flags to `/idd-all` while issue #478 was in review: `--stop <mode>` (#595, the verify stop modes) and `--keep-branch` (#644, keep the run's branch after the merge). Step 0.1 of `idd-all` now runs `rest-queue.py args` before anything else, and that classification refuses every `--` argument it does not know: once the branch of #478 is merged, `/idd-all #19 --stop early` and `/idd-all #19 --keep-branch` would be refused before the step that reads them. The first merge of the default branch into #478 (with #595) already had this defect; nothing checked that the two lists of flags agree.

## What Changes

- `rest-queue.py args` knows `--keep-branch`, and `--stop` with its value (`--stop <mode>` or `--stop=<mode>`); the value is never a positional argument, and `--stop` without a value is refused, as `--cwd` is.
- The requirement says that every flag the single-issue pipeline reads is a flag of the classification, and a check compares the two lists: the flags Step 0.2 of the skill parses and the flags `rest-queue.py` knows.

- The default branch also added the gate's answer file (#623) and `close-stage.py delete-branch` (#644). For an issue of a rest run the gate removes and writes its answer file only with the token of the run, under its lock, as for its round record; `delete-branch` is listed with `confirm-close`, as a command that acts on a merge already made.

## Non-Goals

- Validating the value of `--stop`: Step 0.2 does that, once.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`: Rest mode is selected by a closed list of argument forms; A rest run keeps its review flag; The commands of one rest run do not overlap.

## Impact

- `plugins/issue-driven-dev/scripts/rest-queue.py`, `scripts/close-stage.py`, `scripts/tests/rest-queue/tables_check.py`, `scripts/tests/rest-queue/test.sh`

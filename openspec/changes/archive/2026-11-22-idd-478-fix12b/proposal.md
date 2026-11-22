## Why

While fix round 12 of issue #478 was being checked, the default branch took #595 (the verify stop modes): `close-stage.py gate` now writes the round it judged into the run of an issue, and the new `close-stage.py next` writes its fix answer there, and the close stage merges only a round the gate recorded. Fix round 12 had just made every write of the close stage's own files for an issue of a rest run go through the lock of the run and its token; the two new writes have to follow the same rule, or a session that was taken over could record a round the close stage then merges on.

## What Changes

- `gate` and `next` take `--rest-token`; for an issue of a rest run they write the round record and the fix answer only holding the lock of the run with its token (without it `gate` is unparseable and `next` answers stop).
- The skill passes the token to both in Phase 4.
- The closed lists of the requirement (the writes, the commands that take a token) name `gate` and `next`.

## Non-Goals

- Any change to the stop modes themselves.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`: the review flag and the close stage, and the lock.

## Impact

- `plugins/issue-driven-dev/scripts/close-stage.py`, `skills/idd-all/SKILL.md`, the close-stage and rest-queue tests

**GitHub-side tracker**: #447

## Why

`scripts/git-ignore-block.sh` keeps a promise from #194: it writes only git ignore files, never a path git runs such as `.git/hooks/pre-commit`. `/idd-verify #431` found three gaps that predate #431:

1. The final append follows a symlink. `.git/info/exclude -> ../hooks/pre-commit` put the block into an executable hook; `info -> hooks` wrote `hooks/exclude`; a `.gitignore` linked to a hook did the same through the Stage 4.5 carve-out call.
2. A `.gitignore` target was checked by its basename only, and `mkdir -p` created its parents, so `--target /.gitignore` wrote at the file system root.
3. Without `set -e`, a failed `mkdir -p`, `touch` or append still exited 0, while Stage 4.5 decides from the exit code whether the carve-out was written.

The issue had no maintainer decision comment; this change takes the issue's Expected list as written and picks the smallest rule that refuses when in doubt.

## What Changes

- The helper refuses with exit 2, before writing anything, a target that is a symlink (dangling or not), an existing target that is not a regular file, a target that starts with `-` or ends with `/`, an `info/` directory that is a symlink, and a `.gitignore` whose directory does not exist or is not inside a git work tree (`git -C <dir> rev-parse --is-inside-work-tree` must print `true`; inside a git dir it prints `false`).
- `mkdir -p` is gone: the helper creates `<git-dir>/info` one level when it is missing, and no other directory.
- The helper unsets `GIT_DIR`, `GIT_WORK_TREE` and `GIT_COMMON_DIR` before its checks, so the caller's environment cannot make a directory with a `HEAD` file pass as a git dir or put an outside directory in a work tree.
- A write that fails (`mkdir`, `touch`, the read of the target, `mktemp`, the temp file, `mv`, either append) exits 1 with a message; the header documents 0, 1 and 2.
- The Stage 4.5 warning in `skills/idd-issue/SKILL.md` points at the helper's own message instead of guessing a corrupted block.

## Non-Goals

- Resolving full paths with `realpath`: only the target, `info/` and (through `git -C`) the `.gitignore` directory are checked, because on macOS `/tmp` and `/var` are themselves symlinks.
- A `HEAD` that is a FIFO, which makes any git command in that repository block, the helper's probe included.
- Telling "git is not installed" or "`.git/config` is broken" apart from "not a git repository" in the refusal message.
- The `touch` and the migration `mv` that Stage 4.5 runs on `.gitignore` before calling the helper.

## Capabilities

### New Capabilities

- `git-ignore-block-writer-helper`: the helper's target rules and exit codes. The capability is introduced by the unarchived change `add-third-party-clone-setup`; this change adds its first requirements to `openspec/specs`, with names that do not collide with that change's two requirements.

### Modified Capabilities

(none)

## Impact

- Affected code: `plugins/issue-driven-dev/scripts/git-ignore-block.sh`
- Affected docs: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md` (Stage 4.5 warning and comment), `plugins/issue-driven-dev/CHANGELOG.md`
- Affected tests: `plugins/issue-driven-dev/scripts/tests/git-ignore-block/test.sh` (Test 12), `plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh` (Test 6)
- Callers: Stage 4.5 (`idd-issue`), `scripts/lib/runtime-ignore.sh` (run with `bash -e`) and `_ensure_ignored` in `scripts/idd-edit-helper.py` already treat any non-zero exit as failure; the third-party clone blocks in `idd-issue` and `idd-config` show the helper's message.

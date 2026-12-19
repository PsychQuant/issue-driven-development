Tests are in `plugins/issue-driven-dev/scripts/tests/git-ignore-block/test.sh` (Test 12) and `plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh` (Test 6). Write the test first, see it fail, then change the helper.

## 1. Tests

- [x] 1.1 Test 12 (1)–(5): symlinked `exclude`, symlinked `info/`, `.gitignore` linked to a hook (both directions, relative target, `bash -e`), dangling `.gitignore` link, `.gitignore` under a directory linked into `.git/hooks`; verify: failed against the helper on main
- [x] 1.2 Test 12 (6)–(8): `.gitignore` outside a work tree, under a missing directory, in the git dir, in a missing and an existing subdirectory; `GIT_DIR`, `GIT_WORK_TREE`, `GIT_COMMON_DIR` in the environment; trailing `/`, leading `-`, a directory as target; verify: failed against the helper on main except the leading `-` case, which basename already rejected
- [x] 1.3 Test 12 (9) and the `bash -e` success runs: `info` that is a file, missing `info/` created, read-only `.gitignore`, read-only directory, replacement without a temp file; first write, no-op and replacement under `bash -e`; verify: the exit-1 cases failed on main, the `bash -e` first write failed against a helper that set `HAS_BLOCK` from a bare `grep`
- [x] 1.4 stage45-carveout-migration Test 6: the Stage 4.5 flow on a `.gitignore` linked to a hook returns non-zero and leaves the hook unchanged; verify: failed against the helper on main

## 2. Implementation

- [x] 2.1 [after: 1.4] `scripts/git-ignore-block.sh`: unset `GIT_DIR`, `GIT_WORK_TREE`, `GIT_COMMON_DIR`; refuse leading `-`, trailing `/`, symlinked target, non-regular target, symlinked `info/`, `.gitignore` outside an existing work-tree directory; replace `mkdir -p` with a one-level `mkdir` of `info/`; exit 1 on each failed write; header lists the targets and exit codes; verify: `git-ignore-block` and `stage45-carveout-migration` 0 failures under bash 5 and `/bin/bash` 3.2
- [x] 2.2 [after: 2.1] `skills/idd-issue/SKILL.md` Stage 4.5 comment and warning, `CHANGELOG.md` [Unreleased] Fixed entry; verify: `skill-positional-params`, `skill-arg-parsing` pass

## 3. Wrap-up

- [x] 3.1 [after: 2.2] `spectra validate --all` passes; the suites that run the helper (`idd-tree-lock`, `idd-worktree`, `rest-queue`, `rest-queue-sweep`, `correction-archive`, `correct-flow`, `in-place-correction`) and `git-fixture-isolation` 0 failures

**GitHub-side tracker**: #789

## Why

PR #853 的審查（三個 Codex 席位）在這個 change 的程式上找到的缺陷，這一輪修正。兩件：`.vector-search.db` 不帶星號的規則被人刪掉、或只改了檔尾換行時，`.gitignore` 也被蓋回去；契約用 `archive-settle` 給的路徑 `git add`、`git commit`，路徑裡的 `*` 會被當成 pathspec 比對到別的檔。

## What Changes

- 只在 HEAD 有、而且被拿掉的正是帶星號的那一行時放回 `.gitignore`。
- 契約的 `git add` 與 `git commit` 加 `--literal-pathspecs`，`commit` 只收這些路徑。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`

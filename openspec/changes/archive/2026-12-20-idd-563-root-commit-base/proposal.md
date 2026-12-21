**GitHub-side tracker**: #563

## Why

新開的 repo 第一個 commit 就引用 issue 時，`link-base` 回 `error`，要人手動給 base；手動給 root commit 又會漏掉它自己帶進來的規格。

## What Changes

- `link-base` 改給 git 的空 tree；`links --base` 接受它（其他 tree 仍然不接受）。SHA-256 的 repo 用它自己的空 tree。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/scripts/tests/spec-change-answers/test.sh`, `plugins/issue-driven-dev/scripts/tests/spec-archive-local/test.sh`

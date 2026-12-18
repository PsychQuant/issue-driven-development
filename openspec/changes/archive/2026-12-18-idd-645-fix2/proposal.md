**GitHub-side tracker**: #645

## Why

PR #799 的審查指出：Step 3.6 決定走本機路徑時只看 `origin`，但 fetch 與 push 走的是設定的 `auto_tag.push_remote`，而且 remote 可以有與 fetch 不同的 `pushurl`。這兩種情況下 tag 仍會落在別的 repo。

## What Changes

- `baseline-tag.py place` 多一個 `--remote <name>`（預設 `origin`）：該 remote 的 URL 與每一個 `pushurl` 都指向 issue 的 repo 才回 `cwd`，否則回 `api`。
- Step 3.6 的區塊以 `--remote "$PUSH_REMOTE"` 呼叫。

## Non-Goals

- 只修 PR #799 審查指出的這一點，不擴大範圍。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-issue-baseline-tag`: 見 What Changes。

## Impact

- Affected specs: `idd-issue-baseline-tag`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/baseline-tag.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/baseline-tag-target/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

**GitHub-side tracker**: #850

## Why

`idd-850-list-working-folders` 寫「關掉最小的 root 就清掉 clone」，但 `idd-clone.py cleanup` 在 close 自己跑在那個 clone 裡時一律留著（#836）。兩處說法不一致。

## What Changes

- requirement 與 `idd-all-chain` Step 0.5 的註解都加上條件：從主資料夾執行的 close 才清。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-chain`

## Impact

- Affected specs: `idd-all-chain`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`, `plugins/issue-driven-dev/references/worktree-isolation.md`, `plugins/issue-driven-dev/scripts/tests/idd-workdirs/test.sh`

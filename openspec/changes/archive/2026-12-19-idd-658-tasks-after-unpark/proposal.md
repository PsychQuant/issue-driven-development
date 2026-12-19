**GitHub-side tracker**: #658

## Why

`idd-implement` Step 2 在 `spectra-propose` 之後把 Implementation Plan 留言的清單改成 change 的 tasks。`spectra-propose` 的最後一步會 park 這個 change，parked 的 change 不在工作樹，`tasks.md` 讀不到；plan 留言被改成沒有清單的版本，要到 Step 3 unpark 之後才補回來。中途斷掉時，重跑的人讀到的 plan 沒有清單。

## What Changes

- `spec-change.py tasks --cwd <dir> --change <名稱>`：change 在 parked 清單裡就先 `spectra unpark`，再讀 `tasks.md`，印出 tasks。讀不到、unpark 失敗、或一個 task 都沒有時印 `stop`、結束碼 1。
- `idd-implement` Step 2 在改寫 plan 清單或貼 `## Spec tasks` 之前跑它；不是 `ok` 就停下，不改也不貼留言。
- `references/spec-wrapper.md` 第 3 步寫明 propose 之後 change 是 parked。

## Non-Goals

- 不用 Spectra 的指令去讀 parked 的 change：wrapper 第 4 步本來就要 unpark，提前一步不增加動作。
- 不改 `spectra-propose` 的 park。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 新增一條 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/references/spec-wrapper.md`
  - New: `plugins/issue-driven-dev/scripts/tests/spec-change-open/test.sh`

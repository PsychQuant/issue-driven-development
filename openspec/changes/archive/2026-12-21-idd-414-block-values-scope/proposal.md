**GitHub-side tracker**: #414

## Why

`skill-block-values` 剛寫下的三條要求有兩處與實作對不上：`idd-comment` Step 4 帶了第六個值（隱私等級）卻沒交給 helper 檢查；第一條要求的範圍寫成「所有帶單引號字面值的區塊」，連 `idd-edit` 交給自己 helper 檢查的區塊也算在內。另外 Step 4 每次都抓協作者清單，沒有 mention 的留言也多打一次 API。

## What Changes

- `block-values.py` 加第六種 `scrub`（`enforce`、`warn`、`light`）；`idd-comment` Step 4 把隱私等級交給它檢查。
- 第一條要求的範圍限定為列舉的六個區塊。
- `idd-comment` Step 4 只在留言有 mention 時抓協作者清單。

## Non-Goals

- (none)

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `skill-block-values`: 見 delta。

## Impact

- Affected specs: `skill-block-values`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/block-values.py`, `plugins/issue-driven-dev/skills/idd-comment/SKILL.md`, `plugins/issue-driven-dev/references/self-contained-blocks.md`, `plugins/issue-driven-dev/scripts/tests/block-values/test.sh`, `plugins/issue-driven-dev/scripts/tests/self-contained-gates/test.sh`

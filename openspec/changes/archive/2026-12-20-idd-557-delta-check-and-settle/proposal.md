**GitHub-side tracker**: #557

## Why

`spectra archive` 產生的主規格只有 Purpose 與 Requirements；delta 裡其他的 `##` 段落（例如所有 Example 共用的 fixture）消失，沒有任何訊息。

## What Changes

- `spec-change.py delta-check`：change 還開著時就找出封存會丟掉的段落；apply 之前與封存之前各跑一次，照它印的改 delta 再往下。
- `spec-change.py archive-settle`：封存之後、commit 之前，核對主規格有 delta 的每一個段落，也沒有弄丟原本的段落；不符就停下，不 commit。
- propose 的說明加一句：共用的定義放在 `## Purpose` 底下的 `###`。

## Non-Goals

- 不替 Spectra 把段落補回主規格。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`

**GitHub-side tracker**: #551

## Why

契約第 6 步給的 Implementation Complete 格式沒有 `### Checklist`，照它寫的留言在 `/idd-close` Step 0 一定退回去掃 Diagnosis〈Strategy〉的 checkbox，沒勾的全部擋下結案。

## What Changes

- 契約第 6 步的格式加上 `### Checklist (synced from tasks.md)`，寫明從哪裡抄、Strategy 裡沒有對應 task 的項目怎麼寫。
- 在 verify 之前就要有，verify 才看得到 Strategy 裡沒做的項目。

## Non-Goals

- `idd-all` 的 Spectra tier 照舊不寫這一節：它的清單在 issue 正文的 `### Tasks`。
- 不改 `idd-close` Step 0。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`

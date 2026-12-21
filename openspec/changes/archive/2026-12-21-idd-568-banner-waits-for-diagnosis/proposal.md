**GitHub-side tracker**: #568

## Why

`/idd-list` 的全 blocked banner 寫「所有可控事項已完成，N 個 open issue 全部等待外部回應」。它的觸發條件只看 Actionable now 為空、Blocked 非空，不看待診斷的 issue。實際遇到的列表是 actionable 0、blocked 3、undiagnosed 17：那 17 張的下一步是 `/idd-diagnose #N`，現在就能做，banner 的兩句話都不成立，還會讓人以為不用動。

## What Changes

- 觸發條件改成三個都成立：Actionable now 為空、Needs diagnosis 為空、Blocked 非空。
- banner 的文字（#84）逐字不動；banner 之後關於 Parked 的那一行也不動。
- Step 5 另外兩處寫「觸發條件不變、undiagnosed 不影響它」的句子改掉，全節只有一種說法。

## Non-Goals

- 不改 banner 的文字，不為待診斷的情形另寫一段 banner。
- 不改 footer 的計數與各組的歸類。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `actionability-gate`: 「Blocked-state output is preserved as a distinct display group」加上 banner 的觸發條件。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-list/SKILL.md`, `plugins/issue-driven-dev/references/actionability-gate.md`, `plugins/issue-driven-dev/scripts/tests/idd-list-groups/test.sh`

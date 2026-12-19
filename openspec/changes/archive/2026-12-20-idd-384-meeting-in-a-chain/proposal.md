**GitHub-side tracker**: #384

## Why

`/idd-all-chain` 讀每一張的 phase，`verified` 以外都當成 verify FAIL，並把同一個 root 底下還沒跑的全部清掉。meeting 停在 `diagnosed` 是它該停的地方，卻被當成失敗，連帶丟掉不相干的工作。`/idd-all` 的 Action items 也只看重讀的 type：實作過、後來 Diagnosis 被改成 meeting 的 run，會被寫成停在 diagnosed 的 meeting。

## What Changes

- 新的 `scripts/run-route.sh` 回答這張 issue 的 run 走了哪條路：有沒有這張 issue 的 commit，沒有才看最新受信任 Diagnosis 的 type。
- chain 的分派用它：meeting 另記，不算失敗、不清佇列，它衍生的 issue 照常排入；報告列出下一步。cluster PR 不引用 meeting；整條 chain 沒有 commit 時不 push、不開 PR。
- `/idd-all` Phase 6 的 Action items 用同一個答案。
- chain 的關聯陣列在 zsh 下寫入與讀取的 key 不同（引號成為 key 的一部分），一併改正。

## Non-Goals

- meeting 的單張流程不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-chain`: 見 delta。
- `meeting-issue-type`: 見 delta。

## Impact

- Affected specs: `idd-all-chain`, `meeting-issue-type`
- Affected code:
- New: `plugins/issue-driven-dev/scripts/run-route.sh`, `plugins/issue-driven-dev/scripts/tests/run-route/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/references/chain-flow.md`

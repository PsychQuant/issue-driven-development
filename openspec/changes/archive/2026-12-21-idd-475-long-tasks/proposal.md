**GitHub-side tracker**: #475

## Why

`spectra-archive-post-ic.sh` 把封存的 `tasks.md` 每一項完整列進 Implementation Complete。tasks 文字很長時留言超過 60 KB，腳本不貼，`/idd-close` 就找不到這張 issue 的 checklist。

## What Changes

- 超過上限時，每一項都留著，只截短最長的幾項：找出放得下的最大寬度，超過的以 `…` 結尾，並加一行說明完整內容在封存的 `tasks.md`。
- 截到每項 20 個字元仍放不下時照舊不貼。
- 不改成算字元：GitHub 的上限以哪種單位算沒有查證，位元組比較保守。

## Capabilities

### New Capabilities

- `spectra-archive-post-ic`: 新的 capability。

### Modified Capabilities

(none)

## Impact

- Affected specs: `spectra-archive-post-ic`
- Affected code:
  - Modified: `.claude/scripts/spectra-archive-post-ic.sh`, `.claude/scripts/tests/spectra-archive-post-ic/test.sh`

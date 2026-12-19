**GitHub-side tracker**: #619

## Why

一張 issue 的 run 做到一半時，別的 PR 可能先合併。close stage 在 verify 之後才發現 branch 落後並停下，更新之後整輪 verify 要再跑一次。2026-11-24 的一個批次因此多花了一輪（約 120 萬 token）。

## What Changes

- 新的 `scripts/catch-up.sh`：branch 落後時把 `origin/<default>` 合併進來（merge commit，不 rebase、不 force push）；衝突就收回來、照常往下。
- `idd-all` 在 PR path 的每一輪 verify 之前跑它；合併了東西就先對新的 HEAD 跑 CI 閘門。

## Non-Goals

- 不自動解衝突：branch 照原樣開 PR，報告寫明衝突的檔。
- close stage 對落後 branch 的停止不變：這一輪 verify 進行中別人又合併時，它照舊停下。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
- New: `plugins/issue-driven-dev/scripts/catch-up.sh`, `plugins/issue-driven-dev/scripts/tests/catch-up/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`

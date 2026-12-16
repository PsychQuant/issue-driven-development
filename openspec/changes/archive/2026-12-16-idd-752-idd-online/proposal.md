**GitHub-side tracker**: #752

## Why

`idd-online` 是 `/idd-all #N --pr --review` 的雲端版：一份單檔的 skill，給 plugin 進不去的雲端 session 用。它原本只存在維護者的帳號裡，修改沒有紀錄、也沒有人能審。它在貼出 Diagnosis 之前（A）與貼出報告、push、開 PR 之前（B）各停一次。維護者決定這兩處預設不停（#752，2026-12-14）。

## What Changes

- `docs/idd-online/SKILL.md` 是這份 skill 的正本，plugin 不載入它。
- A、B 兩處預設不停：做完回報貼了什麼、怎麼復原。只有「先看清單」的七項任何一項成立時，才先給使用者看。
- 開新 issue、Plan tier 的 plan、合併、結案、release、`--force` 照舊由使用者決定。
- 隱私檢查不必安裝任何東西：先逐句看，再跑一行 `grep`；commit 在凍結範圍之前查。

## Non-Goals

- 不讓 plugin 本身在雲端 session 裡跑（#416）。
- 不同步任何人帳號裡已經存下來的那一份。

## Capabilities

### New Capabilities

- `idd-online`: 雲端版什麼時候不問就貼出、什麼時候先給使用者看，以及貼出之前的隱私檢查。

### Modified Capabilities

(none)

## Impact

- Affected specs: idd-online（新增）
- Affected code:
  - New: docs/idd-online/SKILL.md
  - New: plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
  - Modified: docs/commands.md
  - Modified: plugins/issue-driven-dev/CHANGELOG.md

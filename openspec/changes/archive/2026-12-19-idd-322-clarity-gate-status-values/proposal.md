**GitHub-side tracker**: #322

## Why

`/idd-diagnose` Step 0.5 用兩個 grep 數未解決的列：`| surfaced |` 與 `| deferred |`。Status 寫成範本以外的值（三次實例都是 `open`，由 model 或人手寫）時兩個都不符合，那一列被算成零，診斷照常開始。閘門要擋的正是這種還沒回答的問題。

issue 的第二個缺陷（block 讀過 `## Current Status`）已經在 #343 修掉（`scripts/tests/clarity-block-and-row` 的 D5 到 D8），這裡保留那個行為。

## What Changes

- 讀取搬進 `scripts/clarity-gate.py`，skill 只呼叫它。
- Status 欄由表頭找，逐列讀那一格。五個值（`surfaced`、`deferred`、`resolved`、`dismissed`、`passed`）之外的值、空的格、太短的列，都算未解決；拒絕的訊息列出五個值與那一列寫了什麼。
- block 的第一張表有表頭但沒有 Status 欄時，每一列都算未解決。
- 讀不到 issue 本文時停下，不當成沒有 block。
- 沒有變的：`surfaced` 與 `deferred` 的判定、已登記的 reason、沒有 block 時放行、code fence 裡的 block 不算、block 在一到三級標題結束、沒有表頭的列只在某一格正好是 `surfaced` 或 `deferred` 時才算。

## Non-Goals

- 不改 `/idd-issue` multi-finding 模式（手寫 clarity 列的來源）與 `/idd-all` close stage 對同一張表的讀法：另開 issue。
- 不放寬大小寫或粗體：`Surfaced`、`**resolved**` 不是五個值之一，算未解決。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-diagnose-clarity-gate`: 新增兩條 requirement。

## Impact

- Affected specs: `idd-diagnose-clarity-gate`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/clarity-gate.py`、`plugins/issue-driven-dev/scripts/tests/clarity-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`、`plugins/issue-driven-dev/scripts/tests/clarity-block-and-row/test.sh`

**GitHub-side tracker**: #775

## Why

一次盤點常常發現好幾張 issue 卡在同一個前提上。前提改變時，維護者需要一個地方討論「哪些事要一起決定、決定之後影響哪些工作」。現在得自己挑出相關的 issue、整理證據，再重寫一次剛才的討論。`/idd-issue --no-multi-finding` 能把一份來源放進一張 issue，但共同的決策要自己整理，後續的檢查還可能另開議題。

維護者 2026-12-17 的決定：只做 `/idd-issue last` 與 `/idd-issue last #N #M …`；取材以主題為準；已經有同一主題的討論 issue 時補一則留言，不開新的，不先問。

## What Changes

- `/idd-issue` 多一個模式：第一個位置引數恰好是 `last`、其餘位置引數都是 issue 號時，把同一個主題整理成一張 `type=meeting` 的 issue。其他呼叫的行為不變。
- 新的 `scripts/issue-last.py`：`args`（讀引數）、`marker`（討論 issue 的標記）、`sources`（讀指名的 issue，讀不到的列為缺口）、`find`（用 REST 列 issue 找已有的討論）、`check`（草稿的段落、標籤、涵蓋範圍與待決事項）。
- 新的 `references/issue-last.md`：流程與封閉列舉。`skills/idd-issue/SKILL.md` 只加入口。
- 入口文件同步：plugin `README.md`、`references/usecase-routing.md`、`docs/commands.md`。

## Non-Goals

- `--open`（盤點全部 open issue）與 `--draft`（本機預覽）：決定先不做，`args` 會拒絕並說明。
- 不改 multi-finding、bundle、milestone、sister sweep 各段；`last` 只是不進它們。
- 不修改、不關閉來源 issue，也不另開子議題。
- 「是不是同一個主題」不寫成程式：沒有指名 issue 時由模型判斷，script 只列候選。

## Capabilities

### New Capabilities

- `idd-issue-last`: `/idd-issue last` 的引數、取材、草稿檢查與查重。

### Modified Capabilities

(none)

## Impact

- Affected specs: `idd-issue-last`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/issue-last.py`
  - New: `plugins/issue-driven-dev/scripts/tests/issue-last/test.sh`
  - New: `plugins/issue-driven-dev/references/issue-last.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/usecase-routing.md`
  - Modified: `plugins/issue-driven-dev/README.md`
  - Modified: `docs/commands.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

**GitHub-side tracker**: #407

## Why

第一輪（change `idd-407-guard-git-clean`）的規則在 `git clean` 帶 `x` 或 `X` 而沒有 `d` 時，只看 `clean` 後面有沒有不是選項的字；沒有就放行。這等於靠解析來豁免：`echo . | xargs git clean -fx`、`env -S "git clean -fx"` 這類包裝會從別處補上路徑，而帶路徑的 `git clean -fx` 實測會刪掉歸檔。第一輪也只認 `git` 加 `clean` 兩個字，`git-clean -fdx` 不算。

維護端協調者 2026-12-18 的指示：照這個 repo「guard 寧可 fail closed，不做 parser 例外」的慣例，有歸檔時 `git clean` 加上 `-x` 或 `-X` 一律擋，只有確定不會碰到歸檔路徑的寫法才放行，分不清就擋；程式名也要認 `git-clean`（含路徑與 `.exe`）。威脅模型是 agent 出錯，不追求涵蓋所有繞法。

## What Changes

- `hooks/archive-read-guard.py` 的 `_git_clean_in`：條件改成「有 git clean（`git` 加 `clean`，或程式名 `git-clean`）而且有帶 `x` 或 `X` 的短旗標」就擋；放行的只剩一種寫法，整個指令就是 `git clean` 加上 `f`、`x`、`X`、`q`、`n`、`--force`、`--quiet`、`--dry-run` 這些旗標。拒絕訊息與 docstring 跟著改。
- 測試加兩組「第一輪會通過」的案例：包裝與前綴（12 個指令），`git-clean` 程式名（7 個指令）。`git status && git clean -fX` 從放行改成擋。
- `skills/idd-edit/SKILL.md`、`README.md`、`CHANGELOG.md` 的文字改成與最後的行為一致。

## Non-Goals

- 涵蓋所有繞法（alias、變數組出來的旗標、別的刪檔指令）；限制清單照舊列在規格裡。
- 解析或 stat `git -C`、`cd` 的目標。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `correction-archive`: 「read guard 拒絕會刪掉歸檔的 git clean」這條 requirement 的擋與放行條件。

## Impact

- 影響的程式：`plugins/issue-driven-dev/hooks/archive-read-guard.py`
- 影響的文件：`plugins/issue-driven-dev/skills/idd-edit/SKILL.md`、`plugins/issue-driven-dev/README.md`、`plugins/issue-driven-dev/CHANGELOG.md`
- 影響的測試：`plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh`
- 使用者看得到的改變：在有歸檔的 repo 裡，`git clean -fx` 只有單獨一個呼叫、前後不接任何東西時才不會被擋。

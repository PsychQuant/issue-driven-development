**GitHub-side tracker**: #545

## Why

`idd-ci-gate.sh run` 的判定會隨啟動它的方式改變。沒有 job control 的 shell 腳本用 `&` 把閘門放到背景時，shell 把 SIGINT 與 SIGQUIT 設成忽略；被忽略的訊號跨 `exec` 與 `setsid` 都會保留，所以 `ci.command` 與它啟動的行程都在忽略這兩個訊號的狀態下執行。專案的檢查裡若有送 SIGINT 的測試（測 Ctrl-C 的處理），這些測試固定失敗，與被檢查的 commit 無關；紀錄與輸出都看不出原因。一次閘門可能要幾十分鐘，而本機 CI 失敗不自動重跑，所以一次這樣的失敗會用掉一次要維護者同意的重跑。

## What Changes

- 閘門在啟動檢查的子行程裡（`exec` 之前）把 SIGINT 與 SIGQUIT 還原成預設動作。submodule 的初始化那一步同樣處理。
- 閘門啟動時這兩個訊號有任何一個是忽略的，紀錄多一行，寫出哪幾個被忽略、檢查是以預設動作執行的。都不是忽略時，紀錄沒有這一行。
- 經 `close-stage.py run` 啟動閘門的路徑不必另外改：還原是閘門自己在啟動檢查時做的。

## Non-Goals

- 另一個做法「發現 SIGINT 被忽略就不執行、回 `error`」。它讓背景啟動的閘門一律不能用，而還原之後判定已經與前景相同。
- 其他訊號的處置（封閉列舉只有 SIGINT 與 SIGQUIT，就是背景工作會被設成忽略的那兩個）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 新增一條：檢查以預設的 SIGINT 與 SIGQUIT 啟動，紀錄寫出啟動時被忽略的訊號。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

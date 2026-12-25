**GitHub-side tracker**: #911

## Problem

rest run 裡的一張 issue 跑超過 24 小時之後，close stage 就讀不到這個 run：`rest-review` 印 `unreadable`，`run` 停在 verified。同一個 session 還拿著 run 的 token，`here` 與 `push` 都照常。

## Root Cause

run 的狀態只在 `start`、`next`、`record`、`stop` 寫入，一張 issue 在跑的時候沒有人寫。close stage 讀 review 旗標的那條路（`by_record`）看最後寫入的時間；其他判斷（`reststate` 的 `held`、`run_at`、`may_write`）不看。

## Proposed Solution

issue 的紀錄寫明它屬於哪個 rest run 時，close stage 與其他判斷用同一個讀法（`reststate.run_at`），不看多久沒有寫入。合併與推送之前的檢查不變：拿著 run 的鎖，核對 token、交出的 issue、資料夾的綁定，以及 run 有沒有停止。

## Non-Goals

- 紀錄沒有寫明 rest run 時，24 小時照舊：沒有人結束的舊 run 不擋住使用者指名的 issue。
- 不改 `start`：超過 24 小時沒有寫入的 run，新的 `start` 照舊取代它。
- `here` 照舊只讀不寫。

## Success Criteria

- 25 小時前寫入的 run，`rest-review` 照旗標印 `on` 或 `off`，`init` 成功，`run` 用 run 的 token 合併。
- 同樣的狀態配較早的 token，`run` 停下、不合併。

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/CHANGELOG.md

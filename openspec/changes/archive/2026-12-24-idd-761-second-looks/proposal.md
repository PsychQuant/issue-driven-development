**GitHub-side tracker**: #761

## Problem

#669 那組合併驗證留下的意見裡，還沒處理的幾項：

- `reset` 與 `init` 在拿到 issue 的鎖之前就決定結果能不能刪；`delete-branch` 寫回 `branch_cleanup` 時沒有拿鎖。兩個 session 同時處理同一張指名的 issue 時，可能刪掉或蓋掉另一邊剛寫的合併紀錄。
- 讀前提分數的程式會把 HTML 註解裡的 `### Premise` 算進去，GitHub 並不畫出註解。
- 只有 `state` 資料夾沒有搜尋權限的情況沒有測試。

## Root Cause

- `reset` 與 `init` 的判斷寫在鎖的外面，鎖裡只重看 `run_id`；`delete-branch` 的寫入比這把鎖早寫好，後來沒有補上。
- `intent.premise` 逐行讀 Markdown 原文，只略過 code fence。

## Proposed Solution

- `reset` 要刪哪些檔由一個函式決定，拿鎖之前問一次，拿到鎖之後再問一次，照後一次做。`init` 也這樣決定能不能取代那裡的 run，並在鎖裡刪掉舊結果。
- `delete-branch` 在鎖裡重讀、核對、寫入。記不下「即將刪除」時照舊不刪 branch。
- `premise` 略過從行首開始的 HTML 註解。
- 補上 `state` 資料夾沒有搜尋權限的測試；行為本來就會拒絕寫入。

## Non-Goals

- `settle-merge` 在 issue 已記錄或 run 已停止時要不要拒絕（issue 的第 6 項）：待維護者決定。
- `run` 寫下停止結果之前的檢查，也是在鎖外看的；issue 沒有列，這次不動。
- 只有讀取權限的組織成員貼的 Diagnosis（補記第 7 項），以及接手先前合併的 run（補記第 8、9 項）。

## Success Criteria

- 第一次看完之後才寫進來的「可能已經合併」的結果，`reset` 會留下，連同它的 run；`init` 以 3 結束，什麼都不寫。
- `delete-branch` 等到鎖時結果已經換成別的 run，兩個 branch 都留著。
- 只在 HTML 註解裡寫了 1 分的 Diagnosis，`recheck` 以 1 結束。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `idd-all-rest`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/lib/intent.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/scenario.py, plugins/issue-driven-dev/CHANGELOG.md

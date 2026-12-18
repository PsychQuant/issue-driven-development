**GitHub-side tracker**: #659

## Why

PR #810 的審查在 close stage 沿用閘門結果這件事上找到兩個缺口：

1. 讀取端只看結果的結束時間不早於這次 run 開始。前一次 run 對同一個 commit、同一個指令啟動的檢查若還在跑，新的 run 開始之後它才結束，它的 pass 會被新的 run 沿用。結果沒有綁到是哪一次 run 產生的。
2. 讀取端只拒絕結果檔本身是符號連結，沒有檢查上層的資料夾；寫入端則逐層檢查。

## What Changes

- 閘門在檢查**啟動時**讀 run-state 資料夾裡每個 run-state 檔的 `run_id`，結束時連同結果寫進 `run_ids`。close stage 只沿用 `run_ids` 含有自己這次 run 的 `run_id` 的結果；沒有 `run_ids`、是空的、或只有別的 run，就照舊跑閘門。原本的結束時間條件保留。
- 讀取端對 `.claude`、`.claude/.idd`、`.claude/.idd/state` 逐層做寫入端的同一個檢查（實體資料夾、屬於目前使用者、不是符號連結）。

## Non-Goals

- 由 skill 把 issue 號或 run id 傳給閘門（閘門仍然不從呼叫者拿任何位置或識別碼，自己讀 run-state 資料夾）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 結果檔多記 `run_ids`；沿用條件多一項、路徑檢查擴到上層資料夾。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/lib/ghread.py`
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`

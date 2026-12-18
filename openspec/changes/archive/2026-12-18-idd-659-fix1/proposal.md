**GitHub-side tracker**: #659

## Why

#659 的第一個條件是：結果由閘門自己寫，放在 close stage 選定、而且 run-state 有記錄的位置，不是模型傳進來的路徑。change `idd-659-close-stage-reuses-ci-pass` 做到了前半（閘門自己寫、位置是 close stage 的 run-state 資料夾、沒有路徑經過 skill），但位置沒有寫進 run-state，「是這次 run 的」只靠結束時間綁定。

## What Changes

- `close-stage.py init` 把 run-state 資料夾的路徑寫進 run-state 的 `ci_results`。
- close stage 只在 run-state 有 `ci_results`、而且它等於目前這個 clone 的 run-state 資料夾時，才去讀閘門留下的結果。沒有這個欄位的 run-state（這個版本之前寫的）不沿用任何結果，照舊跑閘門。

## Non-Goals

- 改閘門寫入的位置或檔案格式。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: close stage 沿用 pass 的第一個條件改成「run-state 記錄的位置」。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`

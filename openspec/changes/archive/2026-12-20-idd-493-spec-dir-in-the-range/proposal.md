**GitHub-side tracker**: #493

## Why

`links` 從受審的 revision 讀 `.spectra.yaml`。一份 diff 同時改了規格目錄裡的 requirement、又把 `spec_dir` 指到別的目錄時，檢查看的是那個目錄而回 `ok`。引號裡有跳脫、前後空白或引號後面還有文字的 `spec_dir` 會被讀成另一個路徑，不回 `error`。

## What Changes

- `links`：`spec_dir` 在範圍內改變、而原本的目錄在 head 還有規格時回 `error`。整個搬走的、base 原本沒有規格的照舊。
- 引號裡讀不準的寫法回 `error`。
- `archived` 只看一個 revision，沒有 base 可比，不做這個比對；同一個範圍的 `links` 已經擋下。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/scripts/tests/spec-change-answers/test.sh`

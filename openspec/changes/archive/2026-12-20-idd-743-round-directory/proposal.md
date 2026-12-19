**GitHub-side tracker**: #743, #378

## Why

一輪 verify 的檔案放在系統暫存目錄。macOS 會清掉幾天沒用到的檔案，跨過用量上限的一輪回來時，reviewer 的結果已經不見；沒被清掉的則一直累積，裡面有後來被更正的 issue 內容。

## What Changes

- 目錄由 `verify-round.py new` 建在使用者的 cache 目錄；最後一步由 `remove` 刪掉，PASS、FAIL、abort 都刪（維護者 2026-12-17 的決定，#378）。
- 中斷的一輪保留；超過 14 天沒動過的由下一次 `new` 清掉。
- 目錄不見時說明不見了，不當成沒有 finding。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 新增一條 requirement。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/verify-round.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

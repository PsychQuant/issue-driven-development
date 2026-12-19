**GitHub-side tracker**: #322

## Why

`clarity-gate.py` 只認以 `|` 開頭的表格列，開頭沒有 `|` 的 Markdown 表格整張被跳過，未解決的列變成放行；#322 之前的 grep 抓得到這種列。code fence 的判斷是「遇到三個反引號就切換」，不認 `~~~`，也不看長度與縮排，結尾沒關的 fence 會讓整個 block 被當成不存在。

## What Changes

- 表格列開頭的 `|` 可有可無；表頭是第一個分隔列的上一行。
- code fence 照 CommonMark 判斷。
- 本文結束時 fence 還開著、而且裡面有 block 的標題或列時，擋下並指出是哪一行開的。

## Non-Goals

- 改動其他讀者或其他 requirement 的行為。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-diagnose-clarity-gate`: 見上方 What Changes。

## Impact

- Affected specs: `idd-diagnose-clarity-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/clarity-gate.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/clarity-gate/test.sh`

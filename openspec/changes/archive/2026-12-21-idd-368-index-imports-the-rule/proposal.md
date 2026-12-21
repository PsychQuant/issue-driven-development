**GitHub-side tracker**: #368

## Why

`idd-368-one-matching-rule` 讓 idd-list 的索引 import 共用模組。同一個 capability 裡原有的 scenario 仍寫「helper 以外的 skill 要知道哪個 PR 處理 issue，SHALL call the helper」，兩句互相抵觸：索引沒有呼叫 helper。

## What Changes

- 把「唯一實作」說清楚是哪一件事：「issue N 有沒有既有工作」（證據與 verdict）只有 helper 一份；「這段文字引用 `#N`」的規則只有模組一份。
- 直接 import 模組的程式是封閉列舉：helper 與 `scripts/pr-ref-index.py`，不得類推。
- 原 scenario 改寫成問既有工作的情形，另加一個 scenario 說索引 import 模組。

## Non-Goals

- 不改任何程式或 skill 的行為；這是規格文字的修正。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`: 「One helper SHALL answer whether work already exists for an issue」的文字與 scenario。

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/tests/issue-refs/test.sh`

**GitHub-side tracker**: #343

## Why

PR #853 的審查（三個 Codex 席位）在這個 change 的程式上找到的缺陷，這一輪修正。表頭有兩個 Status 欄時只看第一個，第二欄的 `open` 通過檢查；區塊前後多出來的文字也照樣寫進正文。

## What Changes

- Type、Status 欄各只能有一個；文字除了這個區塊以外不能有別的（區塊之前的文字、區塊結束之後的標題與段落）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-clarify`

## Impact

- Affected specs: `idd-clarify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/clarity-gate.py`, `plugins/issue-driven-dev/scripts/tests/clarity-block-and-row/test.sh`

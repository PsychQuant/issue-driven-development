**GitHub-side tracker**: #915

## Problem

IDD 先 commit 實作再封存，封存時工作樹是乾淨的，`spectra archive` 就不寫 trace 區塊。這個 change 新增或修改的 requirement 因此沒有註記，`archive-settle` 仍然回 `ok`，輸出裡看不出來。

## Root Cause

- `archive-settle` 已經會算這張 issue 的 commit 改了哪些檔，但只用來改寫已經存在的區塊。區塊不在時，算好的清單沒有地方可以寫。

## Proposed Solution

- 這個 change 新增或修改的 requirement，沒有這個 change 的區塊時，`archive-settle` 自己寫一個。日期取封存目錄名稱裡的那一天，檔案全部列在 `code:` 底下。
- 清單只列 git 還追蹤的檔，不列規格目錄底下的檔，也不列不能寫進註記的檔名（不是 UTF-8、含換行或 `-->`）。區塊原本列的檔一個都不剩時，補進去的是同一份清單。
- 沒有檔可以列的時候不寫，用 `trace_missing` 說出是哪幾條。契約把它印出來，不停下。
- 先把新內容轉成 UTF-8 再打開檔案，轉不成時主規格保持原樣。

## Non-Goals

- 不替現有沒有區塊的 requirement 補寫。
- 不分辨測試檔與程式檔，全部列在 `code:`。
- 不要求 task 用 `--file` 記檔。

## Success Criteria

- 有 commit 提到 issue 而且改了規格以外的檔時，這個 change 新增或修改的每一條 requirement 都有一個列出那些檔的區塊。
- 沒有的那幾條都在 `trace_missing` 裡。
- Python 版與 Swift 版的回答與寫出的檔案相同。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/spec-change.py, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/ArchiveSettle.swift, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/references/working-tree-writers.md, plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh, plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py, plugins/issue-driven-dev/CHANGELOG.md

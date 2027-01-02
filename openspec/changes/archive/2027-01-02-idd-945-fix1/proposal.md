**GitHub-side tracker**: #945

## Problem

#945 的 verify 第 1 輪找到三件事：`gh` 太舊時第一次建立附件的 release 會失敗，使用者看得到的地方沒有寫最低版本；「已經存在的 release 不改」的測試看不到經 `gh api` 的修改；規格把 `releases/latest` 說得比實際簡單。

## Root Cause

- 文件只寫需要 `gh`，沒有寫建立附件的 release 用到的 `--latest` 從 2.19.0 才有。
- 測試只認得 `gh release create` 與 `gh release edit`，其他寫入方式不在它讀的範圍。
- 規格寫「最新的一個不是 draft、也不是 prerelease 的 release」，但 GitHub 也可以由人指定哪一個是 Latest。照那一句的字面，`--latest=false` 永遠沒有作用。

## Proposed Solution

- 兩份 README 與 CHANGELOG 寫出建立附件的 release 需要 `gh` 2.19.0 以上。程式不變。
- 測試改成：對 release 的呼叫，除了查看與上傳，每一個都算。
- 規格只說需要的那一半：GitHub 不會用 draft 或 prerelease 回答 `releases/latest`，而只帶 `--latest=false` 時，沒有別的 release 的 repo 仍然會回傳它。Scenario 裡「最新的版本」改成「原本的那一個版本」。

## Non-Goals

- 不替舊版的 `gh` 寫退路：失敗時 script 會印出 `gh` 的原因，而且什麼都沒有上傳。
- 不改 `scripts/attach-upload.py` 的行為。

## Success Criteria

- script 另外用 `gh api` 修改 release 時，Example 四列的檢查都失敗。

## Impact

- Affected specs: `issue-attachments`
- Affected code:
  - Modified: README.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/attach-upload.py (a comment), plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh

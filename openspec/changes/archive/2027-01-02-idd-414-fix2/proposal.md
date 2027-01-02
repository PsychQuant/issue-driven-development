**GitHub-side tracker**: #414

## Problem

#414 第一批的 verify 第 2 輪找到兩件擋住的事。`idd-close` Step 3.6 的清單還是範本文字時，照樣開 issue。掃描看不到寫在引用裡的 bash 區塊，所以三個 skill 的數字少算了。另外，有兩條規格和程式不一致，值裡有換行時區塊會多印出一行。

## Root Cause

- Step 3.6 的檢查只看三個欄位是不是非空的字串，沒有看是不是範本。
- 掃描只認得行首是空白與反引號的 fence。
- 第一條 requirement 改寫時沒有寫明它管哪些區塊。停下的情況只列了三種，少了中止的紀錄檔寫不成的那一種。
- 拒絕路徑的訊息照原樣印出那個路徑；zsh 的 `echo` 又會展開值裡的 `\n`。

## Proposed Solution

- Step 3.6 的檢查多看四件事：類型是不是五種之一、標題填了沒有、標題是不是只有一行、內文的路徑是不是絕對路徑。
- 掃描先拿掉引用的前綴，再認 fence；引用結束，fence 也結束。`limits.tsv` 重新量：`idd-implement` 36、`idd-list` 14、`idd-verify` 88。
- 第一條 requirement 只管兩份清單列出的區塊。
- 停下的情況加上「中止的紀錄檔寫不成」。中止的紀錄不收空白、範本文字與負數。
- 含控制字元的路徑與 label 欄位拒絕；值用 `printf` 印。

## Non-Goals

- 引用裡的三個區塊自己帶值：它們屬於各自 skill 的那一批。
- 寫在清單項目開頭的 fence：目前沒有 skill 這樣寫，寫進 `Known limits`。
- `idd-implement` Step 5.5：另有自己的 PR。

## Success Criteria

- Example 新增的列在 bash 與 zsh 的新 shell 都成立。
- 300 個隨機產生的檔案，把 fence 放進引用前後，掃描的報告相同。

## Impact

- Affected specs: `skill-block-values`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/block-values.py, plugins/issue-driven-dev/scripts/lib/skillblocks.py, plugins/issue-driven-dev/references/self-contained-blocks.md, plugins/issue-driven-dev/scripts/tests/cross-block-vars, plugins/issue-driven-dev/scripts/tests/self-contained-gates, plugins/issue-driven-dev/scripts/tests/block-values/test.sh, plugins/issue-driven-dev/scripts/tests/skill-abort-defined/test.sh, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/skills/idd-update/SKILL.md

**GitHub-side tracker**: #781

## Problem

#781 的 verify 第 1 輪（結論 FAIL）指出，Step 6.5 搬進 script 之後，有些輸入的結果和原本的 bash 不同，規格也有幾句和程式不符：

- 執行 close 的資料夾已經被刪掉時，`detect` 以 2 結束，結案留言少了 `### Distribution Sync`。規格寫的是結果和原本相同。
- `--cwd` 是相對路徑、`--issue` 帶 `#` 這類值，原本的 bash 有答案，script 拒絕，而規格沒有寫。
- 使用者用自己的話回答時，紀錄寫不進去。原本的 bash 會照原文寫。
- `--note` 與 `--mention-attested` 的 placeholder 沒有換掉時照樣執行，文字會出現在公開的留言裡。
- 規格說 `--cwd` 只決定外掛的順序，其實它也決定 `no-repo-change.py` 讀哪一個 clone。規格說 `skill-size` 找得到「理由沒有重寫」，其實只找得到 KB 數沒有改的。

## Root Cause

- `detect` 先用 `block-values.py` 檢查每個值的形狀才開始判斷。那一組檢查是給 bash 區塊用的，比原本的 bash 嚴格。測試給的是另一個存在的資料夾，所以沒有發現。
- `--choice` 只收四個固定的字；`--note` 與 `--mention-attested` 不在檢查的名單裡。

## Proposed Solution

- `detect` 只拒絕沒有換掉的 placeholder，其他的值和原本的 bash 一樣交給掃描去判斷。
- `record` 的 `--choice` 也收使用者自己的話，照原文寫進 `- **Choice**:`，`- **Outcome**:` 和原本的 bash 相同。
- 每一個參數都用 `block-values.py` 的同一條規則認 placeholder：值裡有 `<` 或 `>`。
- `record` 在問 GitHub 之前以 2 結束的情況寫進規格。repository、留言號碼或隱私等級不對時，原本的 bash 也沒有留下紀錄；兩行的回答會讓第二行掉到清單外面，所以維持只收一行。
- 「沒有東西要同步」與「遠端 CI 沒有過」之後接 Step 6.7。舊的文字說跳到 Step 7，會略過 `concurrent-session-tree-lock` 要求的清理。
- 規格改成只寫程式真正做到的程度：`--cwd` 的作用、「不是發布用的 repository」的條件、`skill-size` 看得到什麼。

## Non-Goals

- `record` 不核對號碼是不是這張 issue 的結案摘要，也沒有 `--email-attested`。原本的 bash 也沒有，留給另一張 issue。
- 主規格「Marketplace membership is judged from path and repository sources」的表把 SSH 形式的網址寫成 `<host>`，維持不變。原因是發布前的隱私掃描把 `git` 加 `@` 加 `github.com` 當成電子郵件地址，而 MODIFIED 的 requirement 要整條重寫，每一行都算新增的。表下面有一行說明 `<host>` 是什麼，意思沒有變。

## Success Criteria

- 在被刪掉的資料夾裡，用那個資料夾當 `--cwd`，新舊兩邊寫出相同的紀錄。
- 相對、空的、不存在的 `--cwd`，不是號碼的 issue，不是 `OWNER/REPO` 的 repository，以及使用者自己的話，新舊兩邊的結果都相同。
- 任何一個參數留著 placeholder 時以 2 結束，沒有問 GitHub。

## Impact

- Affected specs: `distribution-detection`, `skill-size`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/distribution-sync.py, plugins/issue-driven-dev/scripts/block-values.py, plugins/issue-driven-dev/scripts/lib/resolve-plugin-candidates.sh (a comment), plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/references/close-retroactive.md, plugins/issue-driven-dev/scripts/tests/distribution-sync/test.sh, plugins/issue-driven-dev/scripts/tests/close-cloud/test.sh, plugins/issue-driven-dev/scripts/tests/skill-size/test.sh, plugins/issue-driven-dev/scripts/tests/skill-size/check.py (its description), plugins/issue-driven-dev/scripts/tests/skill-size/limits.tsv (a comment), plugins/issue-driven-dev/CHANGELOG.md

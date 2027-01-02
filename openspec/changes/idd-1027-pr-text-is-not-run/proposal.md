**GitHub-side tracker**: #1027

## Problem

`/idd-implement` Step 5.5 與 `references/pr-flow.md` 的範本，把模型寫的摘要放在沒有加引號的 heredoc 裡。摘要裡的反引號與 `$( )` 被 shell 當成指令執行，那幾個字從 PR 消失，`$HOME` 也被換成路徑。在 bash 3.2（macOS 內建）上，兩個區塊則在 push 之後以語法錯誤結束，PR 沒有開。

## Root Cause

- 組 PR 正文的 heredoc 要代入 issue 編號這類值，所以不能加引號；由模型填的字放在同一個 heredoc 裡，就一起被展開。#892 改好 `/idd-all` Phase 5 時，把這兩處列為範圍外。
- 這個 heredoc 放在 `$( )` 裡。bash 3.2 把那裡面的引號與 ` #` 當成 shell 的程式讀。
- Step 5.5 讀的編號、branch 與 path 是別的區塊設的變數（#414）。照字面執行時它們是空的，區塊安靜地結束；填進去也只收一張 issue，沒有填的摘要則以範本的原文送出。

## Proposed Solution

- Step 5.5：區塊自己帶值。摘要先寫成檔案，路徑由 `scripts/block-values.py` 檢查，讀進變數再放進正文。issue 收一張以上，兩張以上開一個 cluster PR。branch 從工作的資料夾讀，用完整的 refspec push，push 失敗就停下。
- `pr-flow.md` 的範本：照 #892，三段文字各用一個加引號的 heredoc 寫到暫存檔；沒有改掉的範本文字在 push 之前停下。標題由區塊自己從 GitHub 讀。
- 兩處組正文的 heredoc 都不放在 `$( )` 裡。
- 新的 suite 由 CI 的 `bash32` 工作也跑一次。

## Non-Goals

- 不改送出 PR 的指令與它的隱私檢查，也不改 `/idd-all`、`/idd-all-chain` 的區塊。
- 已經有 open PR 時，Step 5.5 照舊不 push。
- 直接在雲端 session 跑 `/idd-implement` 時，push 沒有經過 `publish-gate.sh`，這一點照舊。

## Success Criteria

- 摘要與標題含反引號、`$( )`、`${HOME}`、單引號、雙引號、反斜線，以及像 heredoc 結尾的一行時，兩個區塊在 bash、bash 3.2 與 zsh 都開出 PR，什麼都沒有執行，每個字原樣到 PR。
- 沒有填、不存在、空白或仍是範本的文字，在 push 之前停下。

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/pr-text-no-expansion/test.sh
  - Modified: plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/references/pr-flow.md, plugins/issue-driven-dev/references/batch-and-cluster.md, plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv, .github/workflows/tests.yml, plugins/issue-driven-dev/CHANGELOG.md

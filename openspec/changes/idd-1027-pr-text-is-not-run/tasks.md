## 1. 測試

- [ ] 1.1 Example「the texts reach the pull request as they were written」：新的 suite `pr-text-no-expansion` 把兩個區塊從文件切出來，填入 shell 會執行的文字，在 bash、zsh 與 macOS 的 bash 3.2 各跑一次；驗證：改之前失敗，另外在原本的區塊上看到填進去的指令執行
- [ ] 1.2 Example「a text that is missing stops before the push」：同一個 suite 逐一試沒有填、不存在、空白與仍是範本的文字；驗證：改之前失敗
- [ ] 1.3 Example「the title and the first lines of the pull request」：同一個 suite 比對一張與三張 issue 的標題與整份正文；驗證：改之前失敗
- [ ] 1.4 Example「which branch Step 5.5 pushes and when it stops」：同一個 suite 用真的 git 與本機的 origin；驗證：改之前失敗

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2, 1.3, 1.4] `skills/idd-implement/SKILL.md` Step 5.5：區塊自己帶值，摘要用檔案帶入，issue 收一張以上，branch 從資料夾讀，用完整的 refspec push，push 失敗就停下；`limits.tsv` 寫上重新量到的數字；驗證：suite 裡 Step 5.5 的各列通過
- [ ] 2.2 [after: 1.1, 1.2] `references/pr-flow.md` 的範本：三段文字各用一個加引號的 heredoc，標題從 GitHub 讀，push 失敗就停下；驗證：suite 裡 `pr-flow.md` 的各列通過
- [ ] 2.3 [after: 1.3] `references/batch-and-cluster.md`：cluster PR 的標題與正文第一行列出全部的 issue；驗證：與 Step 5.5 開出的 PR 相同

## 3. 收尾

- [ ] 3.1 [after: 2.1, 2.2] 兩個區塊都沒有放在 `$( )` 裡的 heredoc，suite 用一項檢查守住；驗證：另外把 bash 3.2.57 放在 `PATH` 最前面跑過整個 suite
- [ ] 3.2 [after: 2.1, 2.2] `CHANGELOG.md` 加一筆；驗證：讀到這兩個檔案的 suite 都通過

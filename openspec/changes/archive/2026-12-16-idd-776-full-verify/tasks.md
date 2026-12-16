## 1. 測試（先寫，先看到失敗）

- [x] 1.1 依 requirement「The fix loop fixes every Blocking and In-scope fix finding until the plugin's stop rule answers stop」，從 skill 檔取出跑 gate 與問 fix 或 stop 的兩個指令，對手寫的報告執行，答案對照 Example 的表。測試檔帶標記 spec-example: idd-online / what the fix loop answers for a round。驗證：suite idd-online-doc 先失敗、改完通過。
- [x] 1.2 依 requirement「Every round dispatches six reviewers, one of them blind and on a second model」，取出 skill 檔給的兩種 Engine 行，放進報告過真的 gate。測試檔帶標記 spec-example: idd-online / which reviewers lines pass the gate。驗證：suite 通過。
- [x] 1.3 依 requirement「The spec change of an issue is written in the cloud session with spxa after the user's consent」，執行 skill 檔裡做 `spectra` 連結的那一行，對假的 spxa 與真的 preflight 檢查。測試檔帶標記 spec-example: idd-online / the spectra link makes the preflight ready。驗證：suite 通過。
- [x] 1.4 「先看清單」的第三個釘點改成修正迴圈停下而不開 PR 的那一列。驗證：suite 通過。

## 2. skill 檔

- [x] 2.1 第 4 節：一輪一輪跑；每一輪貼報告、過 gate、記 run-state、問 `stopmode.decide`；fix 與 stop 各做什麼；安全漏洞與 Rejected 的規則。驗證：1.1 通過。
- [x] 2.2 第 4 節：六席、盲驗拿到什麼與用哪個模型、交給 reviewer 的材料、沒交出結果時重派一次再代審（requirement「A reviewer that returns nothing is dispatched once more before the coordinator stands in」）；報告的 Engine 行與 T。驗證：1.2 通過。
- [x] 2.3 第 3 節：`spectra` 不在時問一次、安裝與連結的指令、照契約做時的三處不同、他說不要時的兩個選擇。驗證：1.3 通過。
- [x] 2.4 第 0 節的表、第 5 節 B 的順序與 PR 本文的條件、第 6 節回報要列的、停下來的地方、鐵律。驗證：suite 通過。

## 3. 文件

- [x] 3.1 `plugins/issue-driven-dev/CHANGELOG.md` 與 `docs/commands.md` 寫上這次的改動。驗證：`idd-online-doc` 全過；`run-all-tests.sh` 的結果與 `main` 相同（這個環境缺 zsh 等工具，有些 suite 在 `main` 上同樣失敗）。

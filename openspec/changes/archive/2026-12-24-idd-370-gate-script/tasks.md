## 1. script

- [x] 1.1 Example「exit codes of the gate script」：`actionability-gate-script` 用替身 `gh` 逐案比對完整的 stdout、結束碼與呼叫，包含讀不到的情況；驗證：預期值是手寫的，把任何一個訊號寫死、或拿掉失敗的處理，都會失敗
- [x] 1.2 [after: 1.1] `scripts/actionability-gate.sh` 的單張模式與 `--implementable`；驗證：舊區塊與新 script 在同一批 fixture 上 stdout 與結束碼相同
- [x] 1.3 Example「what a listing prints」：`--listing` 的整份輸出逐字比對；驗證：只有兩張滿 100 則留言的 issue 多打一次 API
- [x] 1.4 Example「the size of a listing of 47 issues」：行數與前 5,000 位元組；驗證：判定改成和原文交錯印時會失敗

## 2. 四個 skill

- [x] 2.1 [after: 1.2] `idd-implement` 兩處、`idd-plan`、`idd-all` 改成呼叫 script，Step 0.35 的 cluster 迴圈保留；驗證：把區塊從檔案切出來執行，`actionability-gate` 的八種清單結果不變
- [x] 2.2 [after: 1.3] `idd-list` Step 3.7 把 Step 2 的 JSON 一次交給 script；驗證：`idd-list-groups` 執行檔案裡的區塊
- [x] 2.3 [after: 2.1, 2.2] 沒有任何 skill 或 reference 留下複本；驗證：`actionability-gate-script` 掃四個 SKILL.md 與 reference 的 bash 區塊

## 3. 收尾

- [x] 3.1 [after: 2.3] `references/actionability-gate.md` 改寫 Consumer contract，`CHANGELOG.md` 列出 change；驗證：改到的 suite 0 失敗
- [x] 3.2 [after: 3.1] 獨立審查的補正：Example「a row that lacks a field」（`actionability-gate-script`），掃描所有種類的 fence，`idd-all` Step 3b.1 的抓取與挑選分開捕捉；驗證：每一項的檢查在改動前失敗

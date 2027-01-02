## 1. 判定與紀錄

- [x] 1.1 Example「what the field and the flag give」：Step 0.2 讀 `cross_model_quota`；驗證：讀不懂的值停在 verify 之前並警告，`--accept-no-cross-model` 勝過設定
- [x] 1.2 Example「which run stops before verify」：`init --on-quota` 判定並記下 `stop_before_verify`，Phase 4 的區塊讀它；驗證：attended、chain、沒有探測、可用、無法判定都照跑

## 2. 停下之後

- [x] 2.1 [after: 1.2] Example「what the pull request says」：Phase 5 的正文，帶 `--review` 或有停止模式的 run 寫由人決定，其他寫之後的 rest run 可以驗證並合併；驗證：執行 skill 自己的那幾行，沒有報告或多出乾淨的報告都一樣
- [x] 2.2 [after: 1.2] Example「what the close stage does」：`run` 在讀 GitHub 之前停下；驗證：重置之後再跑一次 `init` 的 run 照常合併
- [x] 2.3 [after: 1.2] requirement 的「replaced run」：Phase 4 的區塊拿 Step 0.7 的 `run_id` 比對紀錄；驗證：紀錄是別的 run 的或不在時停下，不 verify、不 push
- [x] 2.4 [after: 1.2] Example「the ways to go on」：報告的 `Next:`、`config-protocol.md` 與 rest run 記下的原因；驗證：從檔案取出文字，檢查三個做法與它們的順序
- [x] 2.5 [after: 1.2] Phase 6 留下紀錄時印的那一行；驗證：執行 `reset --keep-stopped yes`

## 3. 之後的 rest run

- [x] 3.1 [after: 2.1] Example「what holds a pull request back」新增的兩列與「every text Phase 5 can write」：`openpr.py` 的清單加上正文那一句；驗證：資料夾還在或 branch checkout 著時照舊留給人，帶 `--review`、有停止模式、讀不到旗標與雲端 session 的正文讀成由人決定
- [x] 3.2 [after: 3.1] Example「two rest runs」：rest run 接手而沒有驗證的 PR，同一個 run 不再交出它；驗證：資料夾刪掉之後，之後的 rest run 再接手

## 4. 收尾

- [x] 4.1 [after: 2.1, 2.2] requirement「A run whose Codex quota is used up says so at the start and reaches the pull request」與「PR path preserves v2.40.0 behavior」指到新的 requirement；`config-protocol.md`、`CHANGELOG.md` 寫明；驗證：改到的 suite 0 失敗

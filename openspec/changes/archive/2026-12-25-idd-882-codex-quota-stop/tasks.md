## 1. 判定與紀錄

- [x] 1.1 Example「what the field and the flag give」：Step 0.2 讀 `cross_model_quota`；驗證：讀不懂的值停在 verify 之前並警告，`--accept-no-cross-model` 勝過設定
- [x] 1.2 Example「which run stops before verify」：`init --on-quota` 判定並記下 `stop_before_verify`，Phase 4 的區塊讀它；驗證：attended、chain、沒有探測、可用、無法判定都照跑

## 2. 停下之後

- [x] 2.1 [after: 1.2] Example「what the pull request says」：Phase 5 的正文；驗證：執行 skill 自己的那幾行，沒有報告或多出乾淨的報告都一樣
- [x] 2.2 [after: 1.2] Example「what the close stage does」：`run` 在讀 GitHub 之前停下；驗證：重置之後再跑一次 `init` 的 run 照常合併
- [x] 2.3 [after: 1.2] requirement 的「replaced run」：Phase 4 的區塊拿 Step 0.7 的 `run_id` 比對紀錄；驗證：紀錄是別的 run 的或不在時停下，不 verify、不 push
- [x] 2.4 [after: 1.2] 報告的 `Next:`、rest run 記下的原因、Phase 6 留下紀錄時印的那一行；驗證：從 `SKILL.md` 取出文字檢查，並執行 `reset --keep-stopped yes`

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2] requirement「A run whose Codex quota is used up says so at the start and reaches the pull request」與「PR path preserves v2.40.0 behavior」指到新的 requirement；`config-protocol.md`、`CHANGELOG.md` 寫明；驗證：改到的 suite 0 失敗

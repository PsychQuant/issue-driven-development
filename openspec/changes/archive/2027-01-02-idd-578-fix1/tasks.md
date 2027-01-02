## 1. 測試

- [x] 1.1 Example「when a round is a small-fix round」：之後的報告不算數的四種、`openspec/changes/archive` 底下的程式、看不到內容的檔、50,000 位元組、沒有要修的列、Source 與 decision 的各種寫法；驗證：改動之前失敗
- [x] 1.2 Example「what turns small-fix rounds on」：沒有設定、別的值、讀不懂、被 git 追蹤、別人能寫、只在 linked worktree、只在外層資料夾、舊檔名；驗證：改動之前失敗
- [x] 1.3 Example「what the report says of the round」：代審、沒有 `FINDING` 行、沒有報告、`1 / 1`、跨模型沒有完成、別的 profile 都寫 `full, incomplete`；小修正輪的席位數不對時不貼；驗證：改動之前失敗
- [x] 1.4 Example「which seats a small-fix round has」：三個 Claude 席位固定，`save` 拒絕別的席位，換了席位之後舊報告改名；驗證：改動之前失敗
- [x] 1.5 Example「what the prompts of a small-fix round hold」「what the gate makes of the report」：照新的席位改寫，`prompts.sh` 少產生一輪 prompt；驗證：`verify-round` 與 `verify-gate` suite
- [x] 1.6 等待清單與 Step 2.5a 在席位讀不出來時停下，重新凍結的清單有 `shape`：`verify-findings-presence` 與 `verify-diff-freshness` suite；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A round after a small fix has fewer seats」的條件：`verifyhistory.py` 的 `collect` 與 `small_fix`，`verify-round.py` 的 `since_full`；驗證：`verify-small-fix` suite
- [x] 2.2 [after: 1.2] 同一條 requirement 的開關：`verify-round.py` 的 `not_turned_on`；驗證：`verify-small-fix` suite
- [x] 2.3 [after: 1.3, 1.4, 1.5] 同一條 requirement 的席位與報告：`verify-round.py` 的 `shape`、`save` 與 `check`，以及 requirement「Independent-agent cross-verification ensemble」的一句話；驗證：`verify-small-fix`、`verify-round`、`verify-gate` suite
- [x] 2.4 [after: 1.6, 2.1, 2.2, 2.3] 兩份 SKILL.md、`references/`、`docs/commands.md`：預設關著、為什麼、怎麼打開，以及不再成立的六席與五席；驗證：與程式對照過

## 3. 收尾

- [x] 3.1 [after: 2.4] `verify-round` suite 的 `timeout` 檔與 `CHANGELOG.md`；驗證：`run-all-tests.sh` 讀得到那個檔，CHANGELOG 的文字與程式一致

## 1. 測試

- [x] 1.1 suite `clarity-rows`：`list`、`apply` 的 Example「what the helper lists」「what the helper writes」，以及列出的列全部回答之後閘門會放行；驗證：在改之前的程式上失敗
- [x] 1.2 同一個 suite 從 `idd-diagnose` Step 0.5 與 `idd-clarify` Step 6.5 切出區塊執行，對應 Example「what the gate does with a person present」「the same as the gate alone」「after a scan」；驗證：無人值守時的輸出與閘門逐字相同

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/clarity-rows.py`；`issue-body.py` 的 `clarity-status` 移過去，原本的測試改呼叫新的 helper；驗證：suite `issue-body`、`clarity-block-and-row` 0 失敗
- [x] 2.2 [after: 2.1] `idd-clarify`：`--status` 可以帶多個（Example「every --status reaches the helper」），Step 6.5 發問與寫回；驗證：suite `clarity-rows`、`skill-arg-parsing`
- [x] 2.3 [after: 2.1] `idd-diagnose` Step 0.5 先問再判；驗證：suite `clarity-rows`、`clarity-gate`、`self-contained-gates`
- [x] 2.4 [after: 2.2, 2.3] `references/clarity-questions.md` 是怎麼問的唯一一份，`idd-issue` Step 4.6、`unattended-contract.md`、`third-party-target.md`、`MANIFESTO.md` 跟著改；驗證：Example「where the rows are asked」

- [x] 2.5 [after: 2.3, 2.4] 獨立審查的五點：標記在 `--cwd` 的 clone 裡也算、正文原本就有的 `@login` 不擋寫回、拒絕訊息用整份正文的列號、舊表頭的列有問句、沒有寫入權時不問；驗證：Example「where the marker is looked for」「which logins are attested」「the number the message gives」

## 3. 收尾

- [x] 3.1 [after: 2.4] `cross-block-vars/limits.tsv` 的 `idd-clarify` 降到 12，`CHANGELOG.md` 列出 change；驗證：改到的檔案相關的 suite 0 失敗（zsh 不在這台機器上，那一半沒有跑）

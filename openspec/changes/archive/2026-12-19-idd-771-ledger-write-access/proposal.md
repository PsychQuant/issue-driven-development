**GitHub-side tracker**: #771

## Why

follow-up 對照表用留言的 `author_association`（`OWNER`、`MEMBER`、`COLLABORATOR`）判斷作者有沒有寫入權。`MEMBER` 說的是和組織的關係：組織成員對某個 repo 可以只有讀取權，留言仍標成 `MEMBER`。這樣的帳號貼一則帶標記、格式正確的留言，就成為現行的對照表，協調者照它對應，真的缺陷可能被對到不相干的 issue 而不再開。反過來，沒有寫入權的帳號跑 `idd-verify` 時，它貼的表下一輪不被承認，同一筆發現會再開一張。

維護者 2026-12-17 的決定：只改對照表；先用 `author_association` 篩，再用 `ghread.can_write` 確認；查不到就當不可信；執行的帳號沒有寫入權就不貼表、不開 follow-up issue。

## What Changes

- `followup-ledger.py` 的 `read` 與 `apply`：帶標記的留言與不帶標記的舊留言，作者都要先通過 `author_association`，再通過 `ghread.can_write`。每個登入名稱一輪只查一次，而且只查候選留言的作者。
- 查不到某個候選留言作者的權限時，`read` 回 `error`、`legacy` 是 `null`、結束碼 3：不把那則留言當成不存在（那會讓整張表的發現重開）。
- `read` 多回一個 `writer`：執行的帳號有沒有寫入權（`true`、`false`、查不到是 `null`）。
- `apply` 在執行的帳號沒有寫入權或查不到時回 `error`、結束碼 3、不寫輸出檔。
- `idd-verify` Step 5b：`writer` 不是 `true` 時，那一張 issue 不開 follow-up issue、不貼對照表，在輸出說明 finding 留在報告裡。

## Non-Goals

- 其他讀 `author_association` 的地方（Diagnosis 的採信、Implementation Complete 與 plan 的辨認、meeting 交付物）不改（維護者的決定）。
- 不改 `scripts/lib/ghread.py`：`can_write` 照現狀呼叫。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `verify-followup-ledger`: 寫入權改成兩步判定；新增一條 requirement（沒有寫入權的帳號不開也不貼）。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/followup-ledger.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`（Step 5b）
  - Modified: `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

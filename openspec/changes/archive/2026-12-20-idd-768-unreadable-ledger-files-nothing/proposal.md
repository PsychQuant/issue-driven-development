**GitHub-side tracker**: #768

## Why

對照表的第一行被改壞時，`/idd-verify` Step 5b 仍然替比對不到的 finding 建立 issue，並貼一則不帶標記的留言。那時讀不到哪些已經開過，會重複開。維護者 2026-12-19 的決定：對照表讀不出來時一張都不開，發現留在報告裡，等表修好。

## What Changes

- `read` 的結束碼不是 0 時，不論 `legacy` 是清單還是 `null`，都不開 follow-up issue、不跑 `apply`、不貼留言；finding 留在報告，輸出說明，verify 照常往下。
- 不再有「沒有先記下一列就建立 issue」的情況，也不再貼不帶標記的留言。
- `followup-ledger.py` 不改：`legacy` 照樣列出，以前貼過的不帶標記的留言在對照表讀得到時照樣匯入。

## Non-Goals

- 自動修好被改壞的對照表。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `verify-followup-ledger`: 「A ledger that cannot be read does not block the verify round」。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/followup-ledger.md`
  - Modified: `plugins/issue-driven-dev/references/ic-r011-checkpoint.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

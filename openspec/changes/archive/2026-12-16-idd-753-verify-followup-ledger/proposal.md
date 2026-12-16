**GitHub-side tracker**: #753

## Why

`idd-verify` 每一輪都各自把 Follow-up 類的發現開成 issue，不讀前幾輪的結果。同一張 issue 驗證第二輪時，上一輪已經開過 issue 的發現會再開一次；被驗證的 issue 上也沒有一處能看出「哪個發現對到哪張 issue、最近哪一輪還在」。

## What Changes

- 新增 `scripts/followup-ledger.py`：讀出被驗證的 issue 上現行的對照表（`read`），以及依協調者的對應結果算出新的留言內容（`apply`）。它不貼文，貼文仍由 `gh-egress.sh` 做。
- `idd-verify` Step 5b 改成：開 follow-up issue 之前先讀每一張被驗證的 issue 的對照表；協調者判斷這一輪的發現是否與既有的列相同，相同的不再開 issue，拿不準就當成新的；然後整則重寫對照表留言。
- 對照表留言沿用 `### Follow-up Findings Filed` 標題，第一行加上標記與機器讀的資料。一張被驗證的 issue 的現行對照表，是有寫入權的帳號貼的、帶標記的最新一則。
- 多張 issue 共用一份報告（cluster、PR mode）時，每張被驗證的 issue 各有自己的對照表；不屬於任何一張的發現，收進號碼最小的那一張。
- 沒有標記的舊留言只讀不改，裡面開過的 issue 收進對照表。
- `references/ic-r011-checkpoint.md` 新增一個稽核字串 `Already tracked: F<n> (#<issue>)`，並更新 `/idd-verify` 那一列的落點說明。

## Non-Goals

見 design.md 的 Goals / Non-Goals。

## Capabilities

### New Capabilities

- `verify-followup-ledger`: 被驗證的 issue 上跨輪維護的 follow-up 發現對照表，包含它的格式、信任條件、編號、舊留言的匯入、改寫方式，以及 `idd-verify` 在開 follow-up issue 之前怎麼用它。

### Modified Capabilities

(none)

## Impact

- Affected specs: `verify-followup-ledger`（新增）
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/followup-ledger.py`
  - New: `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/ic-r011-checkpoint.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
- 不改：`idd-close`、`idd-list`、`idd-all`、`scripts/close-stage.py`、`scripts/lib/intent.py`、`scripts/verify-gate.py`。

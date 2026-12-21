**GitHub-side tracker**: #571

## Why

rest mode 的判定表只看寫文字的帳號（開 issue 的、正文最後編輯者、留言者）。一張 issue 會不會跑還取決於三個 label（`parking-lot`、`epic`、`north-star`）與它是不是 open，而 GitHub 的 triage 角色沒有寫入權，卻能拿掉 label、重開 issue。指名 `#N` 時是人選了那一張；rest 沒有人選，所以沒有寫入權的帳號可以讓一張被擋下的 issue 變成會跑的。

## What Changes

- 判定表的 `outsider` 多一個輸入：最近一次拿掉 `parking-lot`、`epic`、`north-star`，以及最近一次重開這張 issue 的帳號，都要有寫入權（bot 不算，與 close stage 相同）。
- 這些事件併進讀 open issue 的那一個 GraphQL 查詢，不逐張多讀一次。
- 事件的查詢片段與「事件是誰做的」的讀法放在 `scripts/lib/intent.py`，close stage 的 `issue_meta`、`check_others` 與 rest 共用。close stage 的行為不變。
- 某一張的事件沒讀全（比一次讀到的多）、事件沒有帳號或時間：只有那一張歸 `outsider`，其他張照常。整個欄位不在則照既有規則（回應缺欄位）以 3 結束。

## Non-Goals

- 不看 label 是誰加上去的、標題是誰改的、issue 是誰關的：那些不會讓一張 issue 變成會跑。
- 不改 close stage 的檢查。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`: 見 delta。

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
- Modified: `plugins/issue-driven-dev/scripts/rest-queue.py`, `plugins/issue-driven-dev/scripts/lib/intent.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`

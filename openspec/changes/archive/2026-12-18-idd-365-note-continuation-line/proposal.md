**GitHub-side tracker**: #365

## Why

PR #708 讓 `idd-close` Step 3.6 以留言的「開頭行」找 Diagnosis，略過 `/idd-edit --prepend-note` 加在最上面的附註。審查留下一個漏洞：附註的原因句折到下一行、那一行沒有 `>`、而且以 issue 引用開頭（`#365 …`）時，找分隔線的那一步把它當成標題而提早停下，留言仍然不被選中，residue 的確認就被安靜地略過。

## What Changes

- 找附註的分隔線時，「標題」指 1 到 6 個 `#` 之後不是數字、也不是第 7 個 `#` 的行。以 issue 引用開頭的行、7 個 `#` 開頭的行都是內文。
- `residue-prepend-note` suite 加上這兩種附註，以及「引文、以 issue 引用開頭的內文、沒有分隔線、之後才是 Diagnosis 樣子的標題」不被選中。

## Non-Goals

- 其他以第一行認留言的偵測器（`spec-change.py ic`、`followup-ledger.py`、`close-stage.py` 的 Verify 判讀、`check-closed-without-summary.sh`、Step 0 的清單來源）這裡不改；#365 繼續追蹤。
- 以引文開頭、分隔線之後接 Diagnosis 樣子標題的留言仍會被選中：它與附註的形狀在文字上分不出來，既有的測試也保障「開頭的引文會被略過」。

## Capabilities

### New Capabilities

- `idd-close-residue-acknowledgement`: `idd-close` Step 3.6 怎麼認出最新的 Diagnosis 留言。

### Modified Capabilities

(none)

## Impact

- Affected specs: `idd-close-residue-acknowledgement`（新）
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

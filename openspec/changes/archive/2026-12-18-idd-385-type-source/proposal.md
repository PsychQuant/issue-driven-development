**GitHub-side tracker**: #385

## Why

兩處讀 issue type 的地方沒有寫明來源。

`idd-close` 在四個地方依 `type=meeting` 分支（Meeting close 一節、Step 0 的 gate、closing summary 的 task、summary 變體），沒有一處說 type 從哪裡讀，整份 skill 也沒有呼叫 `idd_diagnosis_type`。它規定的 issue 讀取只有本文，本文由 issue 作者隨時改寫。維護者診斷成 `bug` 之後，作者把本文改成 `## Type` / `meeting`，之後的 close 可以走 meeting 分支：不走一般的 checklist gate、不需要 `/idd-verify`、PR gate 與 merge-completeness gate 當作不適用。`idd-plan`、`idd-implement`、`idd-list`、`idd-all` 從 #383 起都只讀最新一則受信任 Diagnosis 的 `### Type`。

`idd-diagnose` Step 1 把 label 與本文的判讀叫做可機械判定，但三個輸入沒有定義：哪些 label 算 type label（GitHub 預設的是 `enhancement`、`documentation`，不是 `feature`、`docs`）、本文的值不在五個 type 裡怎麼辦、`### Type` 可以寫什麼。已貼出的 Diagnosis 裡，同樣是 label `enhancement` 的 issue 有的記 `feature`、有的記 `enhancement`（gate 讀成 `unknown`）、有的記 `bug`。

## What Changes

- `idd-close` 在 Step 0 之前讀一次 type：最新一則由 OWNER / MEMBER / COLLABORATOR 寫的 Diagnosis 的 `### Type`（`idd_diagnosis_type`），印出 `close type #N: TYPE=…`。只有 `TYPE=meeting` 走 meeting 分支。label 或本文寫 meeting 而 Diagnosis 不是（或沒有受信任的 Diagnosis）時，照 Diagnosis 走一般的 gate，印一行說明，繼續。留言抓不到時停下、不 close。
- `scripts/issue-labels.py` 新增 `type-signals --repo R --issue N`：把既有的 type → label 表反過來讀，印出一行 label 與本文的 type 訊號與兩者決定的結果。`enhancement` 是 `feature`、`documentation` 是 `docs`，label 與本文的值都適用；表以外的值不是訊號；不會由別名得到 `meeting`。
- `idd-diagnose` Step 1 在寫 `### Type` 之前跑這個指令，照印出的 `RESOLVED` 寫（讀不到時重跑一次，仍讀不到就照同一張表人工判讀，不停止診斷）；`### Type` 的開頭只能是五個 type 之一。本文 meeting 的採信判斷（#383）不變。
- `references/actionability-gate.md` 不再把 `idd-close` 列為未涵蓋。
- 新增 `type-source` suite。

## Non-Goals

- 本文 meeting 的採信判斷與作者身分查詢失敗時的處理（#397）。
- 依內容推斷 type 的那一步：它是判斷，仍由模型做。
- 已貼出、`### Type` 不在五個值裡的 Diagnosis：照舊讀成 `unknown`，不回頭修。
- 在 `scripts/lib/actionability.sh` 加讀 label 或本文的函式：gate 的消費端不讀 label 與本文（#383 的決定）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `meeting-issue-type`: meeting close 的 type 來源是最新受信任 Diagnosis 的 `### Type`。
- `idd-issue-labels`: type 與 label 的表也用來讀既有 issue 的 type 訊號。

## Impact

- Affected specs: `meeting-issue-type`、`idd-issue-labels`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/issue-labels.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`、`skills/idd-diagnose/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/actionability-gate.md`
  - New: `plugins/issue-driven-dev/scripts/tests/type-source/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

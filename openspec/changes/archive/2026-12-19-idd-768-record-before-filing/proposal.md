**GitHub-side tracker**: #768

## Why

`idd-verify` Step 5b 先建立 follow-up issue，再把它寫進對照表。這是兩次寫入：在兩者之間中斷（issue 已建立但回應沒收到，或已經拿到號碼但還沒貼出對照表），重跑時對照表裡沒有那一列，協調者把同一筆發現當成新的，再開一張。PR #770 的 verify 另外留下三項，都出在同一個缺口：`apply` 失敗後退回的不帶標記留言只留得住 issue 號，沒開成的發現補不進表；退回之後隔一輪才再提出的發現，它的 issue 已經被收成另一列；已經套用過的報告從頭重跑時，對到既有列的發現沒有留下對應。

維護者 2026-12-17 的決定：先記再開。開 issue 之前先在對照表寫一列，帶一個不變的鍵（被驗證的 issue 號加列編號），開 issue 時把同一個鍵寫進正文；重跑時有鍵沒號碼的列先用鍵搜尋（含已關閉的），找到一張就補回，找到多張或找不到都停下。兩個 writer 的互斥不做。

## What Changes

- 列多一種 `outcome`：`pending`（記下了、還沒有號碼），帶 `intent`（哪一輪記下的）。
- decisions 多三個鍵：`pending`（把沒有 issue 的既有列記成要開）、`not_filed`（確定沒有建立時寫原因）、`keys`（這份報告的哪一筆 finding 對到哪一列，記進該輪的 `seen`）。
- `apply` 多印 `pending`：每一列 pending 的 `marker`（`<!-- idd:followup-key v1 <N>-F<n> -->`），放進 follow-up issue 正文的最後一行。
- 新指令 `followup-ledger.py pending`：對每一列 pending，以 repo 的現行名稱搜尋正文帶著那個 `marker` 的 issue，逐筆回正文核對整行；回 `one`、`none`、`many`、`unknown`。只有 `one` 補回號碼，其餘三種都不建立、那一列留著。
- Step 5b 的順序改成：`apply`（寫下 pending 列）→ 貼出 → 建立 issue → 再 `apply` → 再貼。對照表沒貼成功就不建立。
- `apply` 失敗與對照表貼不出去時，不再退回成不帶標記的留言：建立之前失敗就不建立；建立之後失敗，列已經以 pending 貼在表上，下一輪靠鍵補回。不帶標記的留言只剩 `read` 失敗而 `legacy` 是清單的那一種。
- 新增 `references/followup-ledger.md`：順序、pending 列的三種結束方式、四種答案各自的做法。

## Non-Goals

- 同一張被驗證的 issue 上兩個 session 同時跑 Step 5b 的互斥（維護者的決定）。
- `read` 失敗而 `legacy` 是清單時仍然建立 issue 並貼不帶標記的留言：那時沒有對照表可以先記。這一條既有行為保留，是否也改成不建立留給維護者決定。
- 量 GitHub 搜尋對剛建立的 issue 的延遲：要寫入 GitHub 才量得到。設計不依賴它（查不到就停，不重開）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `verify-followup-ledger`: 新增兩條 requirement（先記再開、用鍵找回 pending 列的 issue）；六條既有 requirement 配合修改。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/followup-ledger.py`
  - New: `plugins/issue-driven-dev/references/followup-ledger.md`
  - Modified: `plugins/issue-driven-dev/references/ic-r011-checkpoint.md`（Section 4.2 多一個字面）
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`（Step 5b 與它在 Step 0 的 task）
  - Modified: `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

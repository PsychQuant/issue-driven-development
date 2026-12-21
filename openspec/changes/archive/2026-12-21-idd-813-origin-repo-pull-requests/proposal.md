**GitHub-side tracker**: #813

## Why

`idd-close` Step 1.5（open PR）、Step 1.55（已合併的 PR，給 merge 完整性檢查）與 Step 4.5（routing outcome）都只問 issue 所在的 repo。程式放在另一個 repo 時（issue tracker 與程式分開，`spec-change.py` 以 `owner/repo#N` 的 commit 寫法支援這種設定），PR 開在程式 repo，三個步驟都看不到它：Step 1.5 在 PR 還開著時照樣通過，Step 1.55 印「no merged PR … direct-commit path」而什麼都沒檢查，Step 4.5 退回看預設 branch 的 commit。#494 之後 `scripts/origin-repo.py` 已經能回答 `origin` 是不是另一個 repo。

決定：獨立的程式 repo 是 `idd-close` 的 PR 路徑支援的設定。

## What Changes

- 新增 `scripts/lib/issueprs.py`（查詢）與 `scripts/issue-prs.py`（給 skill 的輸出）。`origin` 是 github.com 上的另一個 repo 時，在那個 repo 找引用這張 issue 的 PR；只認 `<issue 的 repo>#N` 的完整寫法，那邊的裸 `#N` 不算。
- 輸出的第一列是六種 status 的封閉列舉：`same`、`unknown`、`checked`、`cut`、`unread`、`not-github`。
- Step 1.5：那個 repo 的 open PR 併進原本的清單，gate 照舊。
- Step 1.55：那個 repo 的已合併 PR 併進候選，逐一檢查，警告帶上 repo 名稱。
- Step 4.5：issue 的 repo 沒有 PR 時，那個 repo 裡宣告這張 issue 的已合併 PR 讓 outcome 是 `merged`。
- 查不了時（`origin` 不在 github.com、`gh` 失敗、清單沒讀完、helper 沒跑）三個步驟都印出「the pull requests of origin … were not looked at」，不默默通過；Step 1.55 不印「no merged PR」，Step 4.5 在預設 branch 上也沒有 commit 引用這張 issue 時不寫 `abandoned`。結案不因此被拒絕。

## Non-Goals

- `origin` 不在 github.com 的 repo（GitHub Enterprise、其他 host）：不查，印出來。
- 一個 issue 的程式分散在好幾個 repo：只看這個 clone 的 `origin`。
- 改 `scripts/check-existing-work.sh`（issue 的 repo 那一半的查詢）與開工前的檢查（`idd-all`、`idd-implement`）。
- 查不了 `origin` 的 repo 時拒絕結案。站在 fork 或無關的 clone 裡用 `--repo` 結案的人，`origin` 也讀成「另一個 repo」；拒絕會讓他們關不了。這一點與 Step 1.5 對 issue repo 的查詢（查不了就拒絕）不同，是刻意的。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-merge-completeness`: Step 1.5 與 Step 1.55 也看 `origin` 那個 repo 的 PR。
- `idd-close-routing-outcome`: Step 4.5 多一種 `merged` 的來源。

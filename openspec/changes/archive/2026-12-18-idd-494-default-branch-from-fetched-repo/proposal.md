**GitHub-side tracker**: #494

## Why

`idd-close` Step 1.55 與 Step 1.57 都從 `origin` fetch 預設 branch，卻用 `gh repo view "$GITHUB_REPO"` 取那條 branch 的名稱。用 `--repo` 或設定把 `GITHUB_REPO` 指向別的 repo、程式放在獨立的 repo、或 `origin` 是 fork 時，兩邊不是同一個 repo：拿 A 的 branch 名稱去 fetch B。兩邊的預設 branch 剛好同名時看不出來；不同名時 Step 1.57 以「讀不到預設 branch」擋下結案，Step 1.55 則對一條不存在或不對的 baseline 檢查。

## What Changes

- 新增 `scripts/origin-repo.py`：`--cwd DIR --repo R` 比對 `origin` 的 fetch URL 與 `R`，只印三種回答（`same`、`other <host/owner/repo>`、`unknown`）；`default-branch --cwd DIR` 印出 `origin` 的 HEAD 指向的 branch。URL 不印出（可能帶憑證），只印 host 與名稱。
- Step 1.55 與 Step 1.57：回答是 `other` 時，預設 branch 的名稱由 `origin` 自己回答，並印一行寫明 `origin` 是哪個 repo；`same` 與 `unknown` 照舊用 `gh repo view`。
- Step 1.55：預設 branch 讀不到時印一行「could not read the default branch」、不檢查、結案繼續（原本會拿空的名稱去 fetch）。Step 1.57 讀不到時照舊是 `error`、停下。

## Non-Goals

- `origin` 與 `GITHUB_REPO` 不同時不擋結案：issue 與程式分在兩個 repo 是支援的設定（`spec-change.py` 的 `names_issue` 就認「獨立的程式 repo」的寫法），擋下會讓這種設定無法結案。
- `origin` 的 URL 讀不成 repo（本機路徑等）時不改行為：既有的 `spec-close-gate` 測試以本機路徑當 `origin`，並保障「`gh repo view` 失敗就停下」。
- PR 仍然在 `GITHUB_REPO` 查；程式 repo 的 PR 開在別處時 Step 1.5 與 1.55 找不到它，這是既有的限制，不在這裡處理。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-merge-completeness`: 新增「預設 branch 的名稱向被 fetch 的 repo 問」的 requirement（Step 1.55 與 Step 1.57 共用）。

## Impact

- Affected specs: `idd-close-merge-completeness`
- Affected code:
  - Added: `plugins/issue-driven-dev/scripts/origin-repo.py`、`plugins/issue-driven-dev/scripts/tests/origin-repo/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh`、`scripts/tests/spec-close-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

**GitHub-side tracker**: #861

## Why

程式放在另一個 repo 時，PR 開在那裡並引用 `OWNER/REPO#N`。`check-existing-work.sh` 只讀 issue 所在 repo 的 PR，第二次 run 得到 `clear`，會再做一次。

## What Changes

- `origin` 是 github.com 上的另一個 repo 時，也讀那裡的 open 與已合併 PR（`lib/issueprs.py`，一次呼叫各讀一次），算成 E1、E2、E3。
- 預設 branch 與「已 merge 的殘留」以那個 repo 為準。
- 那些 PR 讀不到時，不是 `blocked` 的 verdict 一律 `unknown`，包括原本是 `resume` 的。
- `idd-close` 不用這些證據（它有 `issue-prs.py`）。

## Non-Goals

- `--skip-branches` 時不看 `origin`。
- commit 訊息（E6）的規則不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/check-existing-work.sh`, `plugins/issue-driven-dev/scripts/lib/issueprs.py`, `plugins/issue-driven-dev/skills/idd-close/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/references/pr-issue-matching.md`, `plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`

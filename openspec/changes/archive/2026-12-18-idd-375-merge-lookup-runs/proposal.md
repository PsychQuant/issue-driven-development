**GitHub-side tracker**: #375

## Why

`idd-close` Step 1.55 查「提到這張 issue 的已合併 PR」，把它的 head commit 交給 `check-merge-completeness.sh`。這一段的 jq 篩選式從 2026-08-15 起多了一個反斜線（`#\\($n)`），jq 以 `Regex failure` 結束，查詢結果是空的，這一步就印出「no merged PR / feature branch … direct-commit path」，即使 issue 有已合併的 PR。`gh pr list` 自己失敗時走的也是同一句。這句話說的是「看過了、沒有」，實際上是「沒看到」。沒有任何測試執行這一段。

## What Changes

- 修正 jq 篩選式（`#\($n)`），與 `references/pr-issue-matching.md` 的契約一致。
- 這一段自己讀 issue 的建立時間（原本只在註解裡），不依賴沒有任何步驟指派的變數。
- 查詢有三種結果，封閉列舉：找到、確實沒有、查不到。查不到時印「could not look up the merged pull requests」那一行並繼續結案（與既有的 rc=4「could not verify」同一種處理），不印「no merged PR」。
- SKILL.md 以 `# >>> merge-completeness`／`# <<< merge-completeness` 標出這一段；新 suite `close-merge-lookup` 把它抽出來，在 bash 與 zsh 下對替身 `gh` 與真的 origin、clone 照原文執行。

## Non-Goals

- 多個候選 PR 時檢查哪一個（#533）、預設 branch 與 origin 是否同一個 repo（#494）各有自己的 change。
- 不改 `check-merge-completeness.sh`。

## Capabilities

### New Capabilities

- `idd-close-merge-completeness`: `idd-close` Step 1.55 怎麼找到要檢查的 head commit，以及找不到、查不到時說什麼。

### Modified Capabilities

(none)

## Impact

- Affected specs: `idd-close-merge-completeness`（新）
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Added: `plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

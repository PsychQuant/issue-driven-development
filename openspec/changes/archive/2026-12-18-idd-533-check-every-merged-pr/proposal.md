**GitHub-side tracker**: #533

## Why

`idd-close` Step 1.55 用「已合併、內文提到 `#N`、在 issue 之後建立」的 PR 找要檢查的 head commit。符合的不只一個時它取第一個。第一個常常是別張 issue 的 PR，只在說明裡提到這一張（例如「剩下的小項記在 #N」）：開 follow-up issue 的那張 PR 一定提到它。這時被檢查的是別的 branch，這張 issue 自己的 PR 沒有被檢查，結果仍回報乾淨。SKILL.md 原本只要求「印出有 N 筆候選」，那只讓人知道有好幾個，沒有讓對的那一個被檢查到。

## What Changes

- 每一個候選都交給 `check-merge-completeness.sh`，不取第一個。候選不只一個時印一行，寫明有幾個、各是哪個 PR。
- 警告與「could not verify」的說明都帶上是哪一個 PR（或本機 branch）。任何一個候選有沒落地的 commit，就走既有的詢問（orchestrated close 照舊停下）。
- 不依 branch 名稱或 `Refs #N` 挑出「自己的」PR：那是解析式的豁免，挑錯就漏檢。
- 回來的 head 不是 commit id 的，不交給 git，當作查不到。

## Non-Goals

- 不改比對規則（`references/pr-issue-matching.md` 的精篩與時序檢查）。
- 被點名的是別張 issue 的 PR 時，不自動略過；由人判斷，選 `close anyway` 並寫明。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-merge-completeness`: 新增「每一個候選都檢查」的 requirement。

## Impact

- Affected specs: `idd-close-merge-completeness`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/pr-issue-matching.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-merge-lookup/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

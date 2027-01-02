**GitHub-side tracker**: #998

## Problem

這個 repo 的 `marketplace.json` 用相對路徑指向兩個 plugin。新安裝的人因此拿到 `main` 當下的內容，版本號卻是上一次發布的。PR 一合併，改動就到了新使用者手上，沒有人決定過發版。

## Root Cause

- 相對路徑的 `source` 讀的是 marketplace 的 clone，它跟著預設 branch。
- `version` 只決定要不要更新，不決定裝哪一個 commit，也沒有檢查拿兩者比對。

## Proposed Solution

- 兩個 plugin 的 `source` 改成 `git-subdir`，指定發布的 tag；沒有 tag 的版本指定 commit。
- `scripts/marketplace-pins.py check` 到 `source` 的網址確認指定的 tag 或 commit 存在，那裡的版本和 `marketplace.json` 相同。CI 每次都跑。
- README 寫明怎麼試 `main`、怎麼發版。

## Non-Goals

- 不做發版前的檢查清單（另外討論的 `/idd-release`）。
- `/idd-close` 判斷這張 issue 改到哪個 plugin（#574）認不出指定了 tag 的 `source`，放在同一張 issue 的第二個 PR。
- 已經裝到 `main` 內容的人不會退回上一個發布的版本，要等下一個版本號。

## Success Criteria

- 在全新的設定目錄安裝，拿到的是 `marketplace.json` 指定的版本，不是 `main`。
- 只改版號而沒改 tag 名稱、指向不存在的 tag、或改回相對路徑時，CI 失敗。

## Impact

- Affected specs: `plugin-release-source`（新）
- Affected code:
  - New: scripts/marketplace-pins.py, plugins/issue-driven-dev/scripts/tests/marketplace-pins/test.sh
  - Modified: .claude-plugin/marketplace.json, .github/workflows/tests.yml, README.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md

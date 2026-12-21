**GitHub-side tracker**: #363, #364

## Why

`/idd-issue` 可以把 issue 開在使用者不擁有的 repo，執行的目錄也可以是不相干的資料夾。照 skill 的文字執行會留下三種痕跡：target 被寫進目前目錄的設定（之後在那裡開的 issue 全部導向別人的 repo）；`### Clarity Surface`、deferred placeholder、milestone、`## Current Status` 與 dashboard comment 被寫進別人的公開 issue；`/idd-clarify` 不解析 `--repo`，在別的 clone 裡會去改同編號的另一張 issue。維護者 2026-12-17 的決定：取最小形式一次修完；只看有沒有寫入權；Clarity 的結果只顯示、不存檔；`idd-diagnose` 的閘門不改；Current Status 改寫到家目錄底下的本機紀錄。

## What Changes

- 新增 `scripts/target-place.py`：`relation`（`same`、`fork`、`cross-a`、`cross-b`）、`remember`（`write`、`skip`）、`access`（`write`、`third-party`，讀不到就當 `third-party`）、`name`（檢查 `--repo` 的值）、`record`（寫本機紀錄）。
- `idd-issue`：Step 0.5.E 在不是 git work tree 的目錄不做偵測，要求指定 target；Step 0.5.F 先問 `remember`，`skip` 時不寫設定、不動 `.git/info/exclude`，印一行「此次 target 不會被記住」；第三方 clone 改追蹤自己 repo 的那一格（#192）照舊寫回；用文字點名的 target 視同 `--target`。Step 3.5 (c) 與 4.5 沒有寫入權時不建 milestone。Step 4.6 把 `--repo` 傳給 `/idd-clarify`，沒有寫入權時失敗也不在正文加 placeholder。
- `idd-clarify`：Step 1 解析 `--repo`；有 `--repo` 時 Step 2 不看目前的目錄；Step 6 沒有寫入權時只把區塊顯示在終端機，不寫入、不存檔。
- `idd-update`：Step 5 沒有寫入權時把 Current Status 寫到 `<家目錄>/.claude/.idd/<owner>/<repo>/<N>/current-status.md`，正文不改。
- dashboard comment：沒有寫入權時不貼、不更新（`references/dashboard-comment.md`，四個 lifecycle skill 的接線處各加一句）。
- 新增 `references/third-party-target.md`（規則的正本）；`references/config-protocol.md` 的寫回規則與 `references/working-tree-writers.md` 補上。

## Non-Goals

- baseline tag：維持 #645 的行為（tag 打在 issue 所在的 repo，目前的目錄不是它的 clone 時經 API 建立）。決定寫的是「只在 cwd 的 repo 等於 target 或其 fork 時打」，與 #645 有測試保障的行為不同，留給維護者決定。
- `idd-diagnose` 的 Clarity 閘門、`idd-diagnose` 自己寫進正文的 `## Clarification` 區塊與它開的 sister issue。
- Step 0.5.E 與 0.6 用的 `gh repo view`（GraphQL）。
- 讓 `idd-list` 或 `idd-update` 讀本機紀錄。
- Step 4.7 的 sister sweep（#429，另一個 change）。

## Capabilities

### New Capabilities

- `third-party-target`: issue 在別人的 repo、或執行的目錄不是它的 clone 時，IDD 不留下哪些痕跡，以及本機紀錄放在哪裡。

### Modified Capabilities

- `idd-clarify`: Step 4.6 的委派帶 `--repo`，正文的區塊與 placeholder 只在有寫入權時寫入；新增 `--repo` 的 requirement。

## Impact

- Affected specs: `third-party-target`, `idd-clarify`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/target-place.py`
  - New: `plugins/issue-driven-dev/references/third-party-target.md`
  - New: `plugins/issue-driven-dev/scripts/tests/target-place/test.sh`、`scripts/tests/third-party-target/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`、`skills/idd-clarify/SKILL.md`、`skills/idd-update/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`、`skills/idd-implement/SKILL.md`、`skills/idd-verify/SKILL.md`、`skills/idd-close/SKILL.md`（dashboard 那一行）
  - Modified: `plugins/issue-driven-dev/references/dashboard-comment.md`、`references/config-protocol.md`、`references/working-tree-writers.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh`（stub 回答權限）
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

**GitHub-side tracker**: #1004

## Problem

無人值守的 run 會自己合併和結案，`main` 會累積很多 PR。發版由人決定，但沒有一個地方能看到上一版之後多了什麼、算第幾版、有沒有漏。

## Root Cause

tag、PR、issue 與 changelog 各自都在，沒有程式把它們放在一起比對。`/harness-devtools:plugin-deploy` 會發布，但不看這些；`/idd-verify` 看的是一張 issue，不是一批。

## Proposed Solution

- `scripts/release-scope.py`：`check` 列出事實與對不上的地方，`ready` 檢查現在能不能發，`installed` 在空的設定裡安裝一次再比對。程式不做決定。
- skill `/idd-release`：Claude 說明，人決定。人選了「發布」才動手，發布由 `/harness-devtools:plugin-deploy` 做。
- 它是人打的第五個命令（#457 的封閉列舉從四個改成五個）。

## Non-Goals

- 重新審查程式：用 `/idd-verify --pr N`。
- 自動發版；替已合併的 PR 結案。
- 在 IDD 裡另寫一份推送與打 tag 的程式。`harness-devtools` 只有發版的人需要，所以不寫進 `plugin.json` 的 `dependencies`，改成發布前檢查，沒有或太舊就停下並印出安裝指令。

## Success Criteria

- 範圍是 `issue-driven-dev-v7.1.0` 到 `9c48facb` 時，建議 7.2.0，列出沒有條目的 #972 與還開著的 #744、#779、#951。
- 含 PR 962 的範圍建議 8.0.0，指出 15 個命令不能再打而沒有 BREAKING 條目，`idd-route` 另有自己的號碼。
- 沒有人選「發布」時，沒有任何檔案、commit 或 tag 改變。

## Impact

- Affected specs: `idd-release`（新）、`skill-entry-points`、`idd-existing-work-lookup`（匯入 `issuerefs` 的程式清單多一支）
- Affected code:
  - New: plugins/issue-driven-dev/scripts/release-scope.py, plugins/issue-driven-dev/skills/idd-release/SKILL.md, plugins/issue-driven-dev/scripts/tests/release-scope/test.sh
  - Modified: plugins/issue-driven-dev/scripts/tests/skill-description-contract/test.sh, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CLAUDE.md, plugins/issue-driven-dev/references/usecase-routing.md, docs/commands.md, docs/skill-dimensions.md, README.md

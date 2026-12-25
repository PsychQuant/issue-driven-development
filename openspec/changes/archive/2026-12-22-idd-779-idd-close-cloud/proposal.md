**GitHub-side tracker**: #779

## Why

`/idd-all` 能在 Claude Code 雲端 session 裡跑到 verified（#416），但合併之後的 `/idd-close` 列為 not ported：它的 porcelain 被 GitHub 擋（GraphQL 403），留言檢查要的套件在新的 container 裡沒有，shallow clone 讀不到引用 issue 的 commit。維護者要的是不必另外調整、直接打 `/idd-close #N` 就能用，而且雲端跑法寫進原本的 skill。

## What Changes

- 新增 `scripts/lib/cloud-gh.sh`：雲端 session 裡定義 shell 函式 `gh`，用 REST 回答 `idd-close` 各區塊用到的那幾種 porcelain；認不得的形式照舊交給真的 `gh`。本機不定義任何東西。gate 的文字兩邊是同一份。
- 新增 `scripts/cloud-close-prep.sh`：結案開頭跑一次。無人在場或讀不到 repo 就停；留言檢查的套件沒裝時裝 `requirements-egress.txt` 釘住的版本，裝不起來就停；shallow clone 補齊歷史。
- Step 1、1.55、1.6 在歷史補不齊時說「沒有檢查」，不說「沒有」。Step 1.55 會抓 squash 合併的 PR 的 head commit。
- Step 4：issue 沒有真的關上時，區塊失敗並說明摘要已經貼出。
- Step 6.5 在雲端不接發佈的 skill，把要在本機跑的指令寫進 Closing Summary。
- `/idd-all` 在雲端仍停在 verified；提示文字不再說 `/idd-close` 要回本機跑。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`

## Impact

- Affected specs: `cloud-session-runtime`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/cloud-gh.sh`, `plugins/issue-driven-dev/scripts/lib/cloud-gh-rest.sh`, `plugins/issue-driven-dev/scripts/cloud-close-prep.sh`, `plugins/issue-driven-dev/scripts/tests/close-cloud/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/references/claude-code-remote-tools.md`, `plugins/issue-driven-dev/scripts/lib/cloudsession.py`, `plugins/issue-driven-dev/README.md`, `plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh`, `plugins/issue-driven-dev/scripts/tests/cloud-session/text-check.py`, `plugins/issue-driven-dev/scripts/tests/repo-current-name/test.sh`

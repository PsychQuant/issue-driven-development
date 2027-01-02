**GitHub-side tracker**: #460

## Why

有些 repo 的合併本身就是發佈，收不回：marketplace 直接讀預設 branch、Pages、Vercel 或 Netlify。close stage 只認得出會發佈的 workflow。現在要讓這種 repo 停在 verified，只能每次記得帶 `--review`。

## What Changes

- 新的設定檔 `.claude/.idd/repo.json`，進 git，從 `origin` 的預設 branch 讀。`{"auto_merge": false}` 表示這個 repo 的合併與推送預設 branch 都由人做。沒有檔或沒有欄位時照舊；寫錯或讀不到時不合併，並說原因。
- `close-stage.py init` 在開工前印一行；`run` 在開始時與 merge 或 push 之前各讀一次。
- rest run 開頭印同一行，這種 repo 裡不接手 open PR，issue 照跑，各自停在 verified。
- PR 正文寫明由人合併。
- `scripts/repo-settings.py` 顯示與寫入設定，`idd-config repo` 用它。

## Non-Goals

- 不偵測 workflow 以外的發佈管道：要不要打開由維護者決定。
- 不做「需要哪些平台」的欄位（#919）。它加在同一個檔與同一支讀取程式。
- 雲端現在一律不合併，這張不改（#994）。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `idd-all-rest`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/reposettings.py, plugins/issue-driven-dev/scripts/repo-settings.py, plugins/issue-driven-dev/scripts/tests/repo-settings/test.sh
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/lib/openpr.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/skills/idd-config/SKILL.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/working-tree-writers.md, plugins/issue-driven-dev/MANIFESTO.md

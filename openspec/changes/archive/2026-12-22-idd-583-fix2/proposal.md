**GitHub-side tracker**: #583

## Why

PR #867 的審查指出：`git push` 以非零結束被一律記成遠端拒絕。連線可能在遠端收下 commit 之後才斷，那時 commit 已經落地，issue 卻停在沒結案，報告還寫成沒有 push。

## What Changes

- push 失敗後重讀 `origin`：有那個 commit 就照推成功往下走，沒有才算拒絕，讀不到就記成結果不明，不結案、不盲目再推。
- 結果不明時，`reset` 留下結果檔與 run 紀錄，`init` 不覆寫，總報告寫出怎麼接。
- 預設 branch 一律用全名解析，不會被同名的 tag 取代；沒有共同祖先與讀不出來分開處理。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/scripts/rest-queue.py`, `plugins/issue-driven-dev/scripts/lib/reststate.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/references/close-stage-rerun.md`

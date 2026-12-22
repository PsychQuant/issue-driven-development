**GitHub-side tracker**: #583

## Why

`/idd-all` 不帶 issue（rest mode）只走 PR path：使用者選了 direct-commit（`--no-pr`、`pr_policy: never`）時，`rest-queue.py start` 拒絕開始。當初的理由是「兩張之間沒有地方放停下那一張的東西」；現在每一張都在自己從 origin clone 出來的資料夾裡跑，這個理由不在了。維護者決定支援，並核准中斷後在同一個資料夾接著做、保留還沒 push 的 commit。

## What Changes

- 整個 run 走同一條 path，存在 run 的狀態裡，由 `next` 印出。預設仍是 PR、unattended；direct-commit、attended 只在使用者選了它時才走。沒裝 ralph-loop 而被降級的仍然拒絕開始。
- close stage 在 direct-commit 的 push 之前，拿著 run 的鎖再查一次 token，鎖到 push 回來才放：被接手的 session 不會 push。
- `next` 對進行中的那一張另外印出 `ahead`（比 origin 多幾個 commit）與 `resume`（從哪裡接著做）。
- 已經推上去、還沒結案就中斷的，再跑一次 close stage 會認出來，不再推一次。
- 總報告列出每個資料夾裡還沒 push 的 commit。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-all-rest`
- `idd-pr-hitl-modes`

## Impact

- Affected specs: `idd-all-rest`, `idd-pr-hitl-modes`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/rest-queue.py`, `plugins/issue-driven-dev/scripts/close-stage.py`, `plugins/issue-driven-dev/scripts/lib/reststate.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `docs/commands.md`, `docs/workflows.md`, `plugins/issue-driven-dev/references/pr-flow.md`, `plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh`, `plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh`

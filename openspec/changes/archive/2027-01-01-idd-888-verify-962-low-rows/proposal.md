**GitHub-side tracker**: #888、#350、#901、#884、#880、#940、#497、#612

## Problem

PR #962 的 verify 有 7 列 LOW 的 In-scope fix，不擋合併；#612 的 Expected 也還有一件沒有做：

- `idd-all` 的 guardrail 表說「讀不到就當成失敗」，程式、規格與 `close-stage-rerun.md` 都說停下、不記成失敗（#888）。
- 有人在場、Plan tier 的 issue 接著做時，`/idd-plan` 不知道上一則 Verify 有哪些列要先修（#350）。
- issue 宣告 `legacy`、`third-party-clone` 或 `declined` 時，reviewer 沒有拿到「封存的 change 不算 finding」那條規則（#901）。
- CI 閘門停不下它啟動的檢查時，close stage 停下的原因沒有說是哪一個 process group（#884）。
- 主資料夾搬動之後，用 `--dir` 建的 clone 拿不回來；放在預設位置的拿得回來，但標記仍指向舊路徑（#880）。
- rest mode 把 `## Spec tasks`、`## Open change`、`## Plan Aborted` 三種 IDD 自己貼的留言當成人說的話，PR 因此不接手（#940、#497）。
- 沒有記啟動時間的舊鎖，PID 被重用之後仍然當成有人持有（#612）。

## Root Cause

各 PR 分開做，整合之後才看得出來文字與程式、或兩張 issue 的改動之間少了一段。

## Proposed Solution

- 改 guardrail 表的文字。
- Phase 3p 把 Phase 3a 的同一句話交給 `/idd-plan`，它把那些列放在 plan 最前面，核准後再轉給 `idd-implement`。
- code profile 一律帶 `ARCHIVED` 規則。
- `local_ci` 多回傳一段文字，兩個呼叫端接在停下的原因後面。
- 標記指向的主資料夾不在了，而這個主資料夾的紀錄指向這個 clone 時，當成自己的；再次使用時把標記改成現在的路徑。
- `PIPELINE_RE` 加上三種標題。
- 沒有啟動時間的鎖：PID 的 process 比鎖晚超過一小時才啟動，就是被重用了。一小時是給系統時鐘被往前調的餘裕。

## Non-Goals

- 不改鎖的格式，也不改記了啟動時間的鎖怎麼判斷。
- `cleanup` 與 `list` 在 `create` 改寫標記之前，照舊不認主資料夾已經搬走的 clone。

## Success Criteria

- 程式的每一件事各有一個修正前會失敗的測試。

## Impact

- Affected specs: `concurrent-session-tree-lock`, `idd-all-rest`, `idd-pr-hitl-modes`, `idd-verify`, `local-ci-gate`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/idd-clone.py, plugins/issue-driven-dev/scripts/idd-tree-lock.sh, plugins/issue-driven-dev/scripts/lib/ghread.py, plugins/issue-driven-dev/scripts/lib/openpr.py, plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-plan/SKILL.md

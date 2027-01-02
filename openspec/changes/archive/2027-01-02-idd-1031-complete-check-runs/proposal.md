**GitHub-side tracker**: #1031

## Problem

遠端 CI 決定合併時，close stage 只看 `gh pr checks` 的清單。這份清單對同一個名稱只列最晚開始的那一項，所以兩個 job 同名、一個失敗、一個通過時，失敗的那一個可能不在清單上，close stage 照樣合併。

## Root Cause

- #888 已經會讀這個 commit 的每一次 check run，也會分辨「同一個 job 重跑後通過」與「另一個同名的 job 失敗」，但只在有 job 沒有啟動時才讀。
- 那條規則只認得 GitHub Actions 的 job。其他 App 回報的 check 先失敗、後來通過時，會一直算成失敗。

## Proposed Solution

- 清單上全部通過或略過時，一定再讀每一次 check run，照同一條規則判斷。清單本身已經足以停下或還要等時不讀。
- 現在被略過的 check 與通過的用同一條規則：先前失敗的那一次被後來的通過蓋過就不算，沒有蓋過就算。
- 其他 App 的 check run：同一個 App、同一個名稱、較晚開始的那一次通過，才蓋過先前的。
- 讀不到完整的清單時停下，寫明哪些不知道，不記成這個 commit 的失敗。
- 本機閘門決定時不擋合併，只在報告列出。

## Non-Goals

- 不改 `/idd-close` 的發布檢查（Step 6.5）：它看的是發布用的 commit，不決定合併。
- 不分辨兩個 workflow 用 API 各自回報、名稱又相同的 check run：GitHub 的回答沒有可以分辨的欄位，以較晚開始的那一次為準。

## Success Criteria

- 兩個 workflow 有同名的 job，一個失敗、一個通過，結果是失敗；改動之前這個測試得到 `merged`。
- 同一個 job 重跑後通過的 commit 照常合併。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/lib/ghread.py, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py, plugins/issue-driven-dev/references/close-stage-rerun.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md

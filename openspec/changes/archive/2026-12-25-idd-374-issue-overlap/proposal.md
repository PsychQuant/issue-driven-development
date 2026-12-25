**GitHub-side tracker**: #374

## Why

`/idd-all #A #B` 每張 issue 一個 PR。幾張 issue 改同一批檔案時，每合一個，其餘的都可能要 rebase，CI、審查與合併也各做一次。2026-10-26 的決定：不偵測別的 open PR；一次開工多張、而且它們的 Diagnosis 指到同一批檔案時，建議合成一個 cluster PR。

## What Changes

- 新增 `scripts/issue-overlap.py`：讀每張 issue 最新的受信任 Diagnosis，印出指到同一批檔案的組、共用的檔案、沒有比對的 issue 與原因。只讀，不改任何東西。
- `/idd-all #A #B` 在開始第一張之前問它一次：PR path 有人在場、推得上去時每組問一題，其他情況只回報。只比對已經貼出的 Diagnosis，不替沒診斷過的 issue 先跑診斷。
- `idd-implement #A #B` 印出同一個比對結果，照使用者給的清單往下。
- 幾處文件把 `/idd-all #N #M --pr` 寫成一個 cluster PR，改成 `idd-implement`。

## Non-Goals

- `/idd-all` 不自己把一組 issue 跑成一個 cluster PR。
- 單張 issue 與 rest mode 不比對；`check-existing-work.sh` 不擴大。
- 不比對 Conflict Class 點名的資源：它是自由文字。

## Impact

- Affected specs: `parallel-orchestration`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/issue-overlap.py, plugins/issue-driven-dev/scripts/tests/issue-overlap/test.sh
  - Modified: plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/references/parallel-orchestration.md, plugins/issue-driven-dev/references/batch-and-cluster.md, plugins/issue-driven-dev/references/pr-issue-matching.md, plugins/issue-driven-dev/CLAUDE.md, plugins/issue-driven-dev/CHANGELOG.md, docs/workflows.md, docs/skill-dimensions.md

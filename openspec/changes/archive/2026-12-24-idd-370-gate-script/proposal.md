**GitHub-side tracker**: #370

## Problem

actionability gate 的那一段（抓最新受信任的 Diagnosis、讀三個訊號、要判定、印出來）在 `idd-implement` 有兩份、`idd-plan` 與 `idd-all` 各一份、reference 一份，`idd-list` 還有一份變體，全部靠手動保持一致。`idd-list` 每張 open issue 印五行，原文長度沒有上限，issue 多的時候判定可能被輸出上限切掉。

## Root Cause

- 規則（`scripts/lib/actionability.sh`）與「哪一則是 Diagnosis」（`scripts/latest-diagnosis.py`）各只有一份，把它們接起來的步驟沒有。
- 測試逐位元組比對各份複本，只能看出不一致，看不出一起寫錯。

## Proposed Solution

- 新增 `scripts/actionability-gate.sh`：單張的模式印出的內容與結束碼和原本的區塊相同；`--implementable` 給 `idd-implement` Step 0.35 的 cluster 迴圈用；`--listing` 吃 `idd-list` Step 2 的整批結果，一次判完。
- `--listing` 每張一行判定，全部的判定先印；原文集中在後面一個區塊，只列擋下該張的那幾句，超過 300 字元截短並寫明。
- 四個 skill 呼叫它，不留複本；reference 說明呼叫方式。

## Non-Goals

- 不改任何判定規則，也不改 `allowed-tools`（#341 的決定）。
- 不改 `rest-queue.py`：它用自己已經讀到的資料問同一個 library，不印這兩段；測試比對兩邊的分組與 type 相同。
- 不改寫成 Swift（#864）。

## Success Criteria

- 同一批 issue，舊區塊與新 script 的 stdout 與結束碼相同，讀不到的情況也一樣。
- 47 張 issue 的清單印 48 行；每張都有數萬字元的原文時，判定仍全部在最前面。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/actionability-gate.sh, plugins/issue-driven-dev/scripts/tests/actionability-gate-script/test.sh
  - Modified: plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/skills/idd-plan/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-list/SKILL.md, plugins/issue-driven-dev/references/actionability-gate.md, plugins/issue-driven-dev/scripts/lib/actionability.sh, plugins/issue-driven-dev/scripts/block-values.py, plugins/issue-driven-dev/scripts/tests/block-values/test.sh, plugins/issue-driven-dev/scripts/tests/idd-plan-cwd/test.sh, .github/workflows/tests.yml, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/scripts/tests/idd-list-groups/test.sh, plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv, plugins/issue-driven-dev/CHANGELOG.md

**GitHub-side tracker**: #439

## Why

`idd-issue` 的 Step 3.A 與 3.G 建立 issue 時一律帶 `--label "$TYPE"`。Type 是 bug、feature、refactor、docs、meeting 五種，GitHub 的預設 label 只有 `bug`、`enhancement`、`documentation` 等九個，沒有 `feature`、`refactor`、`docs`、`meeting`。`gh issue create` 與 gh-egress 的 REST 寫入遇到不存在的 label 都拒絕整個 create，所以在預設 label 的 repo 上，五種 type 有四種建不出 issue。Step 3.5 的註解還寫「bug/feature/refactor/docs 是 repo 預設」，這句話是錯的。

## What Changes

- 新增 `scripts/issue-labels.py`：`resolve` 依 type 與指定的 label 回答哪些 label 存在於 repo；`exists` 回答單一 label 是否存在（0 存在、1 不存在、2 查詢失敗）。
- Type 對應的 label 名稱是封閉列舉：bug → `bug`；feature → `feature`、`enhancement`；refactor → `refactor`；docs → `docs`、`documentation`；meeting → `meeting`。由左到右試，帶第一個存在的。
- Step 3.A、3.G 的 primary 與每個 tracking repo 的 create，都先跑 `resolve`，只帶它印出來的 label。一個都不存在時不帶 label、照常建立，stderr 寫出少了哪個。不問人，不自動建 label。
- 查詢失敗不算不存在：那個 label 不帶，訊息寫查詢失敗。
- Step 3.5 的 `label_exists()` 改成呼叫 `issue-labels.py exists`，查 label 的程式只留一份。
- Step 3.5 那句錯的註解改掉；Step 5 的報告寫實際帶上的 label 與沒帶上的原因。

## Non-Goals

- `--bundle-mode` 的 `epic` label 檢查（仍是 `gh label list --search`，GraphQL）。
- 替 repo 建立缺少的 label。
- 其他 skill 建 issue 時帶的 label。

## Capabilities

### New Capabilities

- `idd-issue-labels`: `idd-issue` 建立 issue 前怎麼決定帶哪些 label。

### Modified Capabilities

(none)

## Impact

- Affected specs: `idd-issue-labels`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/issue-labels.py`
  - New: `plugins/issue-driven-dev/scripts/tests/issue-labels/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/label-exists/test.sh`、`scripts/tests/bundle-epic-create/test.sh`、`scripts/tests/baseline-tag-guard/test.sh`、`scripts/tests/group-primary-guard/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

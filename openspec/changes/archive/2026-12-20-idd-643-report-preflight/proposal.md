**GitHub-side tracker**: #643, #489

## Why

驗證報告貼出後不能改，貼出前卻沒有檢查。Findings 表某一列的文字含直線符號（code span 裡也算）時，GitHub 把它當欄位分隔，Action 欄錯位，`verify-gate.py` 讀不出報告，沒有問題的 run 因此停下，只能整份重貼。

## What Changes

- `scripts/verify-round.py check`：貼出前檢查表格、判定行與筆數，並把 GitHub 渲染的結果交給 `verify-gate.py` 讀；不過就不貼。
- `idd-verify` Step 4 的三個貼報告的區塊都以它開頭；單一 issue 的報告改由檔案貼出。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 新增一條 requirement。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/verify-round.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

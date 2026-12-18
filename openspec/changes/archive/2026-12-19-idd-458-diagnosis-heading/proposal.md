**GitHub-side tracker**: #458

## Why

每一個讀「最新 Diagnosis」的地方都用前綴比對（`(?m)^## Diagnosis` 或 `startswith("## Diagnosis")`），各自帶一份。Diagnosis 之後若有一則標題是 `## Diagnosis Decisions (Step 4 confirmation)` 的留言，閘門讀到的是它：裡面沒有 `### Complexity`，判成 `complexity-missing`，type 讀成 `unknown`。

## What Changes

- 新增 `scripts/lib/diagnosis.py`（標題規則與作者規則的唯一定義）與 `scripts/latest-diagnosis.py`（從分頁的留言選出最新一則受信任的 Diagnosis）。
- 標題規則：某一行是 `## Diagnosis`（前面最多三個空白），後面只有空白，或接一段括號註記。接別的字的是另一種標題。
- `idd-list`、`idd-all`、`idd-implement`、`idd-plan` 的閘門區塊，`idd-all` 的 Step 3b.1、meeting unwind、Phase 4、Phase 5、Phase 6，`idd-close` 的 type 讀取，都改成呼叫這支 script；`ghread.py` 與 `check-diagnosis-readiness.sh` 用同一條規則。

## Non-Goals

- 括號註記的標題（`## Diagnosis (re-run after clarification)`）仍算 Diagnosis：close stage 有測試保障這個行為。issue 要的是「恰為 `## Diagnosis`」，這一點留給維護者決定。
- 不追蹤 fenced code block 裡的 `## Diagnosis`（既有限制，#65）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `actionability-gate`: 新增一條 requirement，定義哪一則留言是 Diagnosis。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/diagnosis.py`, `plugins/issue-driven-dev/scripts/latest-diagnosis.py`, `plugins/issue-driven-dev/scripts/tests/latest-diagnosis/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/lib/ghread.py`, `plugins/issue-driven-dev/scripts/check-diagnosis-readiness.sh`, `plugins/issue-driven-dev/skills/{idd-all,idd-all-chain,idd-close,idd-implement,idd-list,idd-plan}/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh`

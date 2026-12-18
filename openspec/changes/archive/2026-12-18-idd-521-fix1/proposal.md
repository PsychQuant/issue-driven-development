**GitHub-side tracker**: #521

## Why

同一批的 #385 在 `idd-close` 加了一個沒有編號的步驟（〈Step 0 之前：讀 issue type〉），並寫明 `--retroactive` 也跑它。#521 剛把 Retroactive 表寫成封閉的（「沒有列到的步驟不存在」），這一步卻不在表裡，檢查也只認有編號的 `### Step N:` 標題。兩份規格互相矛盾。

## What Changes

- Retroactive 表加一列：〈Step 0 之前〉照常跑，只用來選 Step 2 的 summary 格式；印出 `Close stopped: Step 0` 時不貼 retroactive summary。
- `close-retroactive-table` suite 也檢查沒有編號的 `### Step <文字>：` 標題：每一個在表裡恰好有一列。
- Orchestrated close 的「其餘步驟照常執行」那一句補上兩件同一批新增的事：〈Step 0 之前〉讀不到 type 時停下；Step 1.55 查不到已合併的 PR 或讀不到預設 branch 時只印說明、照常往下。

## Non-Goals

- 不改 #385 的行為，只讓表與它一致。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-retroactive`: 「The retroactive mode says what it does at every step」加上沒有編號的步驟。

## Impact

- Affected specs: `idd-close-retroactive`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-retroactive-table/test.sh`

**GitHub-side tracker**: #642

## Why

一次 `/idd-all` 連續三輪 verify 都是 FAIL，每一輪的 Blocking 都是上一輪修正在同幾個文字轉換函式裡引進的缺陷。第三輪有一位 reviewer 用隨機輸入走真正的流程、檢查輸出的結構性質，找到三個根因；實作者自己的測試是對一份固定底稿做窮舉，底稿沒有出事的那種形狀。幾秒的本機測試找得到的東西，花了一整輪 ensemble。

## What Changes

- `references/spec-wrapper.md` 第 7 步：Blocking 屬於輸入處理類（封閉列舉四種）時，修正要附一個隨機測試（隨機輸入、真正的入口、結構性質當判準、修正前失敗），通過之後才回 `idd-verify`。
- `idd-implement` Step 0.6 的修正段落指向它。

## Non-Goals

- 不擴到所有修正：只限輸入處理類的 Blocking。證據只有一次 run 的三輪。
- 不在 `idd-verify` 加前置步驟：成本留在造成缺陷的那一邊。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 新增一條 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh`

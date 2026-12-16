**GitHub-side tracker**: #752

## Problem

合併前的跨模型審查找到四項 HIGH：只看最後的 diff 會漏掉中間的 commit；push 的目的地只比對路徑、不比對主機；`pr-check` 回 `ask` 時兩句話互相矛盾；先給使用者看的內容漏了 Current Status 與 dashboard。規格也把有前提的步驟寫成必做。

## Root Cause

A、B 的條件寫成「整個停或整個不停」，沒有寫清楚每一項擋住哪一步。

## Proposed Solution

- 「先看清單」的每一項寫明擋哪幾步；給使用者看的是那幾步會公開的全部文字。
- 逐個 commit 檢查；push 指名凍結的 commit、不帶 tag，目的地同時比對主機與路徑。
- 使用者同意 `ask` 的原因時，明寫它代替 `open`。

## Non-Goals

- 不改「預設不停」這個決定。

## Success Criteria

- suite idd-online-doc 通過，並分別檢查四個引用清單的段落。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-online`: 每個步驟的前提、每個條件擋哪一步、逐個 commit 檢查。

## Impact

- Affected specs: idd-online
- Affected code:
  - Modified: docs/idd-online/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md

**GitHub-side tracker**: #788

## Why

`/idd-edit --correct` 的替換內容多了一段 `Original text` 引文、原有的引文一個都沒動時，拒絕訊息說「沒有逐字保留原有引文」，並指著新加的那一段。讀到的人會去找一個沒有發生的改動。

## What Changes

- 新增引文照舊拒絕，訊息改成說明實際原因（多了一段引文）、指出是哪一段，並寫出這些話該放哪裡（decision 留言）。
- 有引文被改掉或拿掉時，訊息指出的是不見的那一段，不是第一段。

## Non-Goals

- 不放行新增的引文。放行是另一個選項；維持拒絕不會讓任何既有的更正改變結果。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `in-place-correction`: 新增一條 requirement。

## Impact

- Affected specs: `in-place-correction`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-edit-helper.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

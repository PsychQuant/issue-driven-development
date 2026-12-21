**GitHub-side tracker**: #429

## Why

`idd-issue` 的 Step 4.7（linked-context sister sweep）把 `### Linked-Context Siblings Filed` 稽核區塊寫進剛建立的 issue 正文，並預設把 sibling issue 直接開在同一個 repo。issue 開在使用者只有讀取權的 repo 時，這等於在別人的公開 tracker 留下 IDD 的內部註記與額外的 issue，送出後收不回。#363 處理了 Step 4.6，#364 處理了 `idd-update`，Step 4.7 沒有人處理。維護者 2026-12-17 的決定：對別人的 repo 預設不寫任何東西；稽核紀錄存本機紀錄；sibling 只列在最後的報告當建議；要開到上游必須有人在當次明確確認；無人值守時一律不開。

## What Changes

- `idd-issue` Step 4.7 新增一個區塊：問 `scripts/target-place.py access`。不是 `write` 時把稽核區塊交給 `target-place.py record`（檔名 `linked-context-siblings.md`），並印出 `sweep: third-party`；無人值守時另印 `sweep: unattended`。
- `references/third-party-target.md` 新增〈sister sweep〉一節與封閉列舉的第 7、8 項；本機紀錄的檔名清單加上 `linked-context-siblings.md`。
- `references/ic-r011-checkpoint.md` §1.3 的清單從四列改為五列：這是「預設直接開」不適用的第五種情況。
- `references/working-tree-writers.md` 的本機紀錄那一列補上這個寫入者。

## Non-Goals

- `idd-diagnose` Step 3.6、`idd-plan`、`idd-implement`、`idd-verify` 的 sister／follow-up 開單在第三方 repo 的行為。
- 把 sibling 改開到使用者自己的 tracking repo 的選項。
- 讀取本機紀錄的 skill。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `third-party-target`: 新增 sister sweep 的 requirement，本機紀錄多一個檔名。
- `idd-ic-r011-checkpoint`: 「SHALL-tier site 預設直接開」加上第三方 repo 的例外。

## Impact

- Affected specs: `third-party-target`, `idd-ic-r011-checkpoint`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`（Step 4.7）
  - Modified: `plugins/issue-driven-dev/references/third-party-target.md`、`references/ic-r011-checkpoint.md`、`references/working-tree-writers.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/third-party-target/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

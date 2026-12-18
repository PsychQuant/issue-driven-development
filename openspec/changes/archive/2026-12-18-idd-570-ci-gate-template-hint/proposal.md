**GitHub-side tracker**: #570

## Why

`idd-ci-gate.sh` 在沒有 `ci.command` 時回 3（not-configured），訊息只說要在 `.claude/.idd/local.json` 設 `ci.command`。repo 若附了設定範本，新 clone 的人從訊息看不出範本在哪裡，要去翻 issue 或文件才知道怎麼建立本機設定。

## What Changes

- 範本的位置約定為固定檔名 `.claude/.idd/local.json.example`（與設定檔同一個根目錄）。閘門回 3 時，這個檔若是一般檔案，訊息多一句：把它複製成 `.claude/.idd/local.json` 再修改。
- 不存在、是符號連結或不是一般檔案時，訊息與現在相同。
- 閘門只看這個檔在不在，不讀它的內容，也不把它當設定。
- 不新增設定欄位。

## Non-Goals

- 以設定欄位指向範本（要先有設定才找得到範本）。
- 自動把範本複製成設定檔。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: not-configured 的訊息在範本存在時指出它。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

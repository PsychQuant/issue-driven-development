**GitHub-side tracker**: #635

## Why

`idd-ci-gate.sh` 只讀 `.claude/.idd/local.json`。設定只放在舊位置 `.claude/issue-driven-dev.local.json` 的 repo，即使裡面有 `ci.command`，閘門也回 3（not-configured），訊息只說要在新位置設 `ci.command`，沒有提到舊檔裡已經有指令。使用者看到的是「設定檔明明有指令，閘門卻說沒設定」；unattended 的 `/idd-all` 停在這裡，回報寫不出明確的下一步。

## What Changes

- 閘門照舊只讀新位置，不執行舊位置的指令。會執行指令的設定只認一個經過擁有者、不經連結與未追蹤檢查的位置。
- 閘門回 3 時，若舊位置的檔案是一般檔案、不經連結、解析得出非空字串的 `ci.command`，訊息指名那個舊檔，並說明閘門不讀它。接下來的一句依新位置的檔案在不在分兩種：
  - 新位置沒有檔案：印出搬移指令 `bash <plugin>/scripts/migrate-idd-config.sh --apply <repo 根目錄>`。
  - 新位置已有檔案（沒有 `ci.command`）：搬移工具遇到兩個檔都在時不動它們，所以訊息改說把 `ci` 物件手動複製過去。
- 舊檔的指令內容不印出來。舊檔讀不到、不是一般檔案、是連結、解析失敗或沒有 `ci.command` 時，訊息與現在相同。

## Non-Goals

- 讓閘門執行舊位置的指令。
- 替 `/idd-config` 新增 migrate 指令（`migrate-idd-config.sh` 已經存在）。
- 閘門自己搬移設定檔。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: not-configured 的訊息在舊位置有 `ci.command` 時指名舊檔與搬移方式。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

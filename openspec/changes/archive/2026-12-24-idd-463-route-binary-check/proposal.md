**GitHub-side tracker**: #463

## Problem

`idd-route-wrapper.sh` 從 GitHub release 下載執行檔並直接執行，沒有核對內容。指定的 release 不存在時悄悄改用最新版，還把指定的版本記成已安裝；沒有 `-f` 的 `curl` 會把錯誤頁當成執行檔裝上去。

## Root Cause

- 找位址的迴圈以 `releases/latest` 收尾，下載不看 HTTP 狀態，版本檔不看檔案來自哪裡。
- `plugin.json` 只記版本，沒有可以核對的值。

## Proposed Solution

- 只下載指定版本的檔案，位址是固定的，不查 API；下載失敗就不安裝、不記版本。
- `plugin.json` 可以記 `binaries.idd-route.sha256`；有值就在加執行權限之前核對，不符就不安裝也不執行。已經裝好的檔案每次執行也核對，不符就重新下載；下載不到就不執行。
- 下載中途被中斷時，停下下載並刪掉暫存檔。
- 沒有值時照裝，並印一行說明沒有核對。

## Non-Goals

- 不填 v0.3.0 的 SHA-256：這次讀不到那個 release。
- 沒有值時不停下，免得現在的使用者全部不能用。
- 直接呼叫 `~/bin/idd-route` 的程式不經過 wrapper，這次不加核對。

## Success Criteria

- 指定的 release 不存在、回錯誤頁、檔案是空的或內容不符時，都不會裝上任何檔案，也不會記下版本。

## Impact

- Affected specs: `idd-route-binary`（新）
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/idd-route-wrapper/test.sh
  - Modified: plugins/idd-route/bin/idd-route-wrapper.sh, plugins/idd-route/CLAUDE.md, plugins/idd-route/README.md, plugins/idd-route/CHANGELOG.md

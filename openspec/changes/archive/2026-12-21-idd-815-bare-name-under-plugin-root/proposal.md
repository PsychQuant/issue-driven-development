**GitHub-side tracker**: #815

## Why

`scripts/marketplace-members.py`（`idd-close` Step 6.5 判定「這個 repo 是不是某個 marketplace 的 plugin」的那一半）把字串 `source` 一律當成從 marketplace 根目錄算起的路徑。Claude Code 另外接受 bare name：marketplace 設了 `metadata.pluginRoot` 時，沒有 `/` 的 `source` 解析到 pluginRoot 底下。這種 entry 被讀成「指向別的目錄」；它是 repo 唯一的 entry 時，結案留言寫 `not a distribution repo (skipped)`，不問同步、發版前的遠端 CI 檢查也不跑。沒有真的判定卻記成「判定過、不是成員」，與 #549 是同一類錯。

## What Changes

- 字串 `source` 照 Claude Code 的兩條規則解析（官方 Marketplace reference 的〈Bare names under pluginRoot〉）：bare name（沒有 `/`，也不是 `.`、`..`）在 marketplace 設了 `metadata.pluginRoot` 時解析到它底下；其餘字串，以及在 pluginRoot 底下找不到目錄的 bare name，從 marketplace 根目錄解析。
- 兩條規則都找不到既有目錄的字串、空字串：列為沒有判定，不再當成「不是成員」。
- `metadata.pluginRoot` 有設但不能用（不是字串、空字串、絕對路徑、跑出 marketplace），或 `metadata` 不是物件時，bare name 列為沒有判定。
- 目錄存在但在 repo 之外：照舊是「判定過、不是成員」。
- marketplace host 的收窄（#574）用接上 pluginRoot 之後的路徑判斷 commit 有沒有碰到 plugin。

## Non-Goals

- 檢查 `marketplace.json` 是否合乎 Claude Code 的 schema（沒有 pluginRoot 的 bare name 在 Claude Code 是不合法的寫法；這裡照舊從根目錄解析）。
- 改 object source 的判定。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `distribution-detection`: 字串 source 多一條 bare name 規則；找不到目錄的字串改列為沒有判定。

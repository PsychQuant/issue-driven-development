**GitHub-side tracker**: #355

## Why

`gh-egress.sh` 的機械網只攔家目錄的絕對路徑、`~/.claude.json` 的內容與未確認的 mention。email 地址與 `Message-ID:` 標頭完全靠模型自審。會把日誌、郵件帶進對話的工具上線後（一次實測裡 28% 的日誌行含 email 形狀字串），這類內容被貼進別人的 repo 時沒有任何機械檢查。

## What Changes

- 本機 session 多一項機械檢查：標題與正文裡的 email 地址與 `Message-ID:` 標頭。`enforce` 等級（對 repo 沒有寫入權）拒絕（exit 10）；`warn` 與 `light` 照送，印一行警告。
- 不算的地址是封閉列舉：GitHub 自己的 noreply 地址、保留給文件用的網域、scp 形式 remote 開頭的 `git@host:`。
- 新旗標 `--email-attested <a,b>`：人確認過可以貼出的地址或 Message-ID，由 wrapper 消耗、不傳給 gh。
- 雲端 session 不跑這一項：它已有自己的隱私線（exit 16、`--shown`），行為不變。

## Non-Goals

- 不偵測 UUID、人名或其他識別資訊。
- 不取代模型的隱私自審。
- 不改 mention 檢查對 email 形狀字串的處理（那條是為了避免誤通知）。
- label、assignee、milestone 的值不掃。

## Capabilities

### New Capabilities

- `gh-egress-identifier-net`: wrapper 對 email 地址與 Message-ID 標頭的機械檢查。

### Modified Capabilities

(none)

## Impact

- Affected specs: `gh-egress-identifier-net`（新）
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/gh-egress.sh`
  - Modified: `plugins/issue-driven-dev/scripts/lib/egress_body.py`
  - Modified: `plugins/issue-driven-dev/rules/privacy-scrubbing.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh`

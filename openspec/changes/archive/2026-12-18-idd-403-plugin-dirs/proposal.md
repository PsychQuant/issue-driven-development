**GitHub-side tracker**: #403

## Why

`scripts/check-plugin-presence.sh` 判定「plugin 在不在」只看安裝快取（`~/.claude/plugins/cache/<marketplace>/<plugin>/*/.claude-plugin/plugin.json`）。以 `claude --plugin-dir <path>` 或 Agent SDK 的 `plugins=[{"type": "local", "path": ...}]` 載入的 plugin 不在快取裡，一律被判定為缺少：依賴 superpowers 的 skill 會 fail-fast，`idd-all` Step 0.6 會把 ralph-loop 當成不存在。本機用 `--plugin-dir` 開發 IDD 時，檢查看的仍是快取那一份，會被快取裡停用或較舊的副本誤擋。skill 的 bash 區塊是子行程，看不到 session 的已載入清單；子行程拿得到的只有檔案系統與繼承的環境變數。維護者 2026-12-17 決定：呼叫端以環境變數宣告已載入的 plugin 目錄。

## What Changes

- 新增環境變數 `IDD_PLUGIN_DIRS`：`:` 分隔的絕對路徑；每一項是 plugin 根目錄（自己有 `.claude-plugin/plugin.json`），或「每個子目錄一個 plugin」的資料夾。只比對 `plugin.json` 的 `name`，不比 marketplace。
- 新增 `scripts/plugin-dirs.py`：讀這個變數、判斷每一項（嚴格解析放 Python）。命中時印出 plugin 的目錄；不命中時逐項列出查過的位置與原因（封閉列舉）。
- `check-plugin-presence.sh`：在 `IDD_SKIP_PLUGIN_CHECK` 之後、快取之前查宣告的目錄。命中即定案：不看快取、不跑 enabled 檢查，三參數時 skill 看該目錄，stderr 印出是哪個路徑滿足的。都不命中時照舊查快取；最後仍找不到時，not-found 訊息加列宣告的每個位置與原因。沒有 `python3` 時宣告不算數（fail closed），stderr 說明，照舊查快取。
- 沒有宣告（未設或空字串）時，stdout、stderr 與結束碼逐 byte 不變。結束碼契約不變（0／1／2／3）。
- 檔頭註解與 README 的 Security model 補上這條來源、設定方式與信任模型。

## Non-Goals

- `idd-verify` 的 `PAI_DIR`／`CP_DIR` 與 `idd-comment` 的 `PW_DIR` 直接 `ls` 安裝快取取目錄與版本，不經這支腳本；另開 issue。
- `--plugin-dir` 也收的 `.zip` 與 `--plugin-url`：宣告的是目錄清單，涵蓋不到。
- 雲端 workflow 拿掉 `IDD_SKIP_PLUGIN_CHECK`：雲端改走 #416 的 REST 路徑，不在本張驗收。
- 未宣告時在 not-found 訊息加一行提示：會讓未宣告時的輸出改變；設定方式寫在檔頭與 README。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `superpowers-integration`: "Dual pre-flight at delegation sites" 的「present in the local plugin cache」改成涵蓋呼叫端宣告的目錄，並寫明宣告的形狀、優先序、不算數的原因、沒有宣告時不變。

## Impact

- Affected specs: `superpowers-integration`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/plugin-dirs.py`
  - Modified: `plugins/issue-driven-dev/scripts/check-plugin-presence.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/check-plugin-presence/test.sh`
  - Modified: `plugins/issue-driven-dev/README.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

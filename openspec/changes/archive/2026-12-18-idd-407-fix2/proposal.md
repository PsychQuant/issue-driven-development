**GitHub-side tracker**: #407

## Why

第二輪（change `idd-407-fix1`）留下兩個要補的地方。第一，限制清單的 (a) 被改寫成「先前的呼叫 `cd` 過」，那不是限制：工作目錄會跟著 `cd` 走。真正的限制不見了：工作目錄不在歸檔附近時，`git -C <repo> clean -fdx` 與 `cd <repo> && git clean -fdx` 不檢查。規格說那份清單是完整的，所以要寫回去。第二，放行的那一種寫法（單獨的 `git clean -fx`）只在 repo 根目錄量過；從 `.claude`、`.claude/.idd` 或歸檔自己的目錄執行會不會刪，沒有量過。

## What Changes

- 測試 J1 加上：從 `.claude`、`.claude/.idd`、歸檔目錄與它的 `edits` 目錄執行單獨的 `git clean -fx`、`-fX`，三種配置都保留歸檔（git 2.55 實測）；對照組是從 `.claude/.idd` 執行 `git clean -fx .`，會刪。
- 規格、hook 的 docstring 與 CHANGELOG 的限制 (a) 改回實際的限制。
- hook 的行為不變。

## Non-Goals

- 檢查 `git -C` 或 `cd` 的目標（維持只看工作目錄）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `correction-archive`: 「read guard 拒絕會刪掉歸檔的 git clean」的限制 (a) 與「what git clean deletes」這個 Example 的列。

## Impact

- 影響的程式：`plugins/issue-driven-dev/hooks/archive-read-guard.py`（只有 docstring）
- 影響的文件：`plugins/issue-driven-dev/CHANGELOG.md`
- 影響的測試：`plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh`

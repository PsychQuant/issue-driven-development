**GitHub-side tracker**: #826

## Why

CI 閘門把 `git submodule update --init --recursive` 的 exit 0 當成「submodule 都在」。submodule 設了 `update=none`（在 `.gitmodules` 或 clone 的 git config），或不是 active 時，git 也回 0 但不取出內容。指令接著在缺內容的 checkout 上跑：需要它的建置失敗，被記成 `fail`；不需要它的通過，但檢查的不是 commit 的完整內容。

## What Changes

- submodule 步驟之後，閘門逐一確認 commit 記錄的每個 gitlink（任何深度）都取出在記錄的 commit；有一個不是就 exit 4，不跑指令，訊息寫出路徑與讀得到的原因。
- 沒有 `.gitmodules` 卻有 gitlink 的 commit 同樣 exit 4。
- 新欄位 `ci.optional_submodules`：路徑清單。列在裡面的 submodule 不算缺，它底下的也不看。
- `status` 與 remote mode 也驗這個欄位的型別。

## Non-Goals

- 清單不會讓 git 略過那個 submodule；要不要取出仍由 git 自己的設定決定（`update=none`、`submodule.active`）。
- 已存的通過結果（#659）只認 commit 與指令的雜湊；之後才改清單，不會讓同一個 commit 的結果失效。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 新增一條 requirement，見 delta。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`, `plugins/issue-driven-dev/references/config-protocol.md`, `plugins/issue-driven-dev/CHANGELOG.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`

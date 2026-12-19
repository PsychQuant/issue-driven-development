**GitHub-side tracker**: #552

## Why

`idd-all`、`idd-implement`、`idd-close` 都以程式 repo 呼叫 `check-existing-work.sh`。沒有 remote 的 repo 上 `git fetch origin` 一定失敗，verdict 是 `unknown`，無人值守的 run 每張都記一條 Action item；頂層剛好有名為 `origin` 的目錄時，git 還會把它當成 remote 讀。

## What Changes

- helper 自己看 repo 有沒有 remote：沒有就不 fetch、不算錯誤，在 `notes` 說明；clone 自己的 `idd/N` branch 照讀。三個呼叫端都不必改。
- 不採 issue 寫的「呼叫端帶 `--skip-branches`」：那會連先前中斷的 run 留下的本機 branch 都不看。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-existing-work-lookup`

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/check-existing-work.sh`, `plugins/issue-driven-dev/scripts/tests/check-existing-work/test.sh`

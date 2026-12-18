**GitHub-side tracker**: #539

## Why

`idd-close` Step 3.6 開完 residue 的 follow-up issue 之後呼叫 `scripts/manifest-append.sh`，帶的 `spawned-by`（`idd-close`）與 `spawn-kind`（`residue-followup`）都不在 script 接受的值裡。script 在讀 manifest 之前就以結束碼 2 結束；呼叫後面接了 `2>/dev/null || true`，錯誤訊息不會出現，註解還把它寫成「chain context 不在時安靜略過」。這一段從來沒有寫進過 manifest。

## What Changes

- 拿掉 Step 3.6 的這段呼叫（issue 的做法 2）。residue follow-up 是結案時才開的，而 chain 停在 verified、不自己結案：有人結案時，能把它排進佇列的那一次 chain 已經結束，寫進 manifest 沒有讀者。
- `references/spawn-manifest.md` 寫明兩份列舉是封閉的、`idd-close` 不寫 manifest，以及呼叫端不得吞掉結束碼 2（「沒有 manifest」本來就是結束碼 0）。
- 新 suite `manifest-append-callers`：script 對這兩個值回 2；每個 skill 裡字面的呼叫，`spawned-by` 是它所在的 skill、`spawn-kind` 在 script 的列舉裡；`idd-close` 沒有呼叫。

## Non-Goals

- 不把 `idd-close` 與 `residue-followup` 加進列舉（issue 的做法 1）：沒有 chain 會讀到它。這個選擇需要維護者確認。
- `idd-implement` Step 5.7 的呼叫同樣接了 `2>/dev/null || true`（它帶的值是對的）；改它屬於另一個 skill 的行為，另開 issue。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-spawn-manifest`: 新增「只有四個 spawning skill 寫 manifest」的 requirement。

## Impact

- Affected specs: `idd-spawn-manifest`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`、`plugins/issue-driven-dev/references/spawn-manifest.md`
  - Added: `plugins/issue-driven-dev/scripts/tests/manifest-append-callers/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

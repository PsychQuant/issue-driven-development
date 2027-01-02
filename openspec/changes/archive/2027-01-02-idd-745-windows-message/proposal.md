**GitHub-side tracker**: #745

## Problem

Windows 上沒有 Spectra 指令時，preflight 的訊息寫 `IDD does not install it on Windows yet (#745)`。要做的那件事已經不做了，`yet` 是一個沒有人要做的承諾。訊息出現在使用者自己的 repo 裡，在那裡 `#745` 是另一張 issue，或根本不存在。

## Root Cause

- #745 要移植到 Windows 的 `spectra-cli.swift` 由 #742 的決定（2026-12-17）拿掉，沒有進過 `main`。規格與訊息沒有跟著改。

## Proposed Solution

- 訊息說 IDD 不在 Windows 上安裝 Spectra，並照舊附上 npm 指令。
- 這一條 requirement 的八種訊息都不寫 issue 編號。

## Non-Goals

- 不在 Windows 上詢問要不要用 npm 安裝。
- 停下的時機、結束碼與 JSON 欄位不變。
- `CHANGELOG.md` 7.0.0 與已封存的 change 是當時的紀錄，不改。

## Success Criteria

- Windows 的訊息說不安裝、附 npm 指令，沒有 `yet`；八種訊息都沒有 `#` 後面接數字。
- Python 與 Swift 兩版的訊息相同。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/spec-change.py, plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpectraCommand.swift, plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh, plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py, plugins/issue-driven-dev/CHANGELOG.md

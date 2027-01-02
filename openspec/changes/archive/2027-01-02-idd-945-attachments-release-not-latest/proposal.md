**GitHub-side tracker**: #945

## Problem

repo 還沒有 `attachments` release 時，`scripts/attach-upload.py` 會自己建一個。建好的是一般的 release，所以 GitHub 可能把它當成這個 repo 最新的版本：`/releases/latest` 就指到附件頁，README 的下載連結和找新版的更新程式拿到的是附件，不是程式。

## Root Cause

- `upload()` 執行 `gh release create` 時沒有說這不是一個版本，由 GitHub 自己決定誰是 Latest。
- 只加 `--latest=false` 不夠：GitHub 的 REST 文件寫，Latest 是最新的一個不是 draft、也不是 prerelease 的 release。沒有別的 release 時，用 `--latest=false` 建的那一個仍然是 Latest。這個 repo 就是例子：兩個 release 的標題與說明都和 `scripts/release-idd-binary.sh`（帶 `--latest=false`）寫的一樣，`releases/latest` 仍然回傳其中的 `idd-bin-v0.2.0`（2027-01-02 查）。

## Proposed Solution

- 建立時加 `--prerelease --latest=false`。
- 規格 `issue-attachments` 加一條 requirement：script 建的 release 不進 `releases/latest`，已經存在的 release 不改。

## Non-Goals

- 不改已經存在的 `attachments` release，也不主動提示：它可能是別人建的，或還有別的用途。怎麼自己改寫在 CHANGELOG。
- 不改 `scripts/release-idd-binary.sh`。它建的是 `idd` 執行檔的 release，也只帶 `--latest=false`，要不要改另外決定。

## Success Criteria

- 三種會建立 release 的情況（自己的 repo、別人的 repo 而使用者同意、設定了別的名稱），`gh release create` 都帶著這兩個參數。
- release 已經存在時，script 不建立也不修改。

## Impact

- Affected specs: `issue-attachments`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/attach-upload.py, plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh, plugins/issue-driven-dev/CHANGELOG.md

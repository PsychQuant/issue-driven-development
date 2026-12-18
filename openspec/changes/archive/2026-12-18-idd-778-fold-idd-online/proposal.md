**GitHub-side tracker**: #778

## Why

`idd-online`（`docs/idd-online/SKILL.md`，#752）是 `/idd-all` 的雲端版，另外存一份、靠人手同步：雲端用的是維護者手動上傳到帳號的那一份，repo 改了它不會跟著變。#416 之後 plugin 裝在 user scope 時雲端載得到，`/idd-all` 自己在雲端也走 REST、停在 verified。維護者 2026-12-17 決定：idd-online 是 `/idd-all` 在雲端 session 的一種情形，它的規則全部搬進 `/idd-all`，搬完拿掉那份檔、它的 suite 與它的 capability。

## What Changes

- `/idd-all` 的權限一節多一小節〈雲端 session：先看清單〉：雲端的留言、Current Status、dashboard、push、開 PR 預設不先問；七項的封閉清單有一項成立時，它擋住的步驟 attended 先給人看全文、unattended 不做並回報。follow-up issue 與 from-scratch 的 issue 在雲端先給人看。每一則要貼的文字逐句看、再跑一條不必安裝任何東西的 grep（`scripts/lib/cloud-session.sh` 的 `idd_cloud_privacy_scan`）。
- Step 0.5 多一個雲端區塊 `cloud-start`：沒有 push 權限、origin 指到別處就停；issue 或留言有外人的字時，unattended 停、attended 說明之後每一則都先給人看。
- Phase 2 多一個雲端區塊 `cloud-premise`：Diagnosis 的前提分數 4 以上，或讀不到留言，停在 diagnosed。
- `scripts/keep-commits.sh` 在雲端 push 之前（包括 Phase 5 用的 `--check`）查 origin 的每個 URL，並逐一讀 branch 加進預設 branch 的每個 commit（`idd_cloud_commit_doubts`：隱私的那一行、二進位檔、submodule、LFS 指標、`.github/`、不是這個 session 的身分）；有疑慮就記成 withheld，等人說可以公開。push 不帶 tag 與 submodule。
- Phase 5 的 push 加 `--no-follow-tags --recurse-submodules=no`，本機也一樣（只影響 clone 設了 `push.followTags` 或 `push.recurseSubmodules` 的情形）。
- Phase 6 雲端的回報在 `Next:` 之後加 `Undo:`，逐項寫沒有先問就做的對外動作與怎麼復原。
- 拿掉 `docs/idd-online/SKILL.md`、suite `idd-online-doc`、capability `idd-online`；`docs/commands.md` 改成一句；`references/claude-code-remote-tools.md` 寫明 setup script 從 marketplace 裝 plugin（要的話加 `spxa`），沒有另外上傳的雲端 skill。

## Non-Goals

- #776 補的第六席盲驗 reviewer（另一個模型）：要改 `idd-verify` 在雲端的 engine（pai-ensemble 的席位與報告的 reviewer 數），不在這張。
- #776 的「修到 In-scope fix 也是 0」：`/idd-all` 已有停止模式；雲端像帶了 `--review`，只數 Blocking，這張不改預設。
- `## Current Status` 的換法：`idd-update` 已經用 `current_status_splice.py` 以 CommonMark 解析、讀不準就不寫；idd-online 多的一條（它後面還有別的標題時不換）會改到本機，不在這張。
- `close-stage.py push`（rest mode 與 direct-commit 的 push）的旗標：只在本機跑，不在這張。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`: 雲端的 run 在先看清單成立時先給人看；每一則文字過不必安裝的隱私檢查；每一次 push 之前查 origin 與每個 commit，只推 branch；早停的 push 也過這些檢查。
- `idd-pr-hitl-modes`: existing-work 的查詢不印 PR 的標題與本文。
- `idd-online`: 整個移除，規則搬到上面兩個 capability。

## Impact

- Affected specs: `cloud-session-runtime`, `idd-pr-hitl-modes`, `idd-online`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/keep-commits.sh`、`scripts/lib/cloud-session.sh`
  - Modified: `plugins/issue-driven-dev/references/claude-code-remote-tools.md`、`docs/commands.md`、`plugins/issue-driven-dev/CHANGELOG.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh`、`scripts/tests/check-existing-work/test.sh`
  - Removed: `docs/idd-online/SKILL.md`、`plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh`

**GitHub-side tracker**: #919

## Why

無人值守的 run 只在一台機器、一個平台上跑。測試有一部分只能在別的平台跑時，run 沒有辦法說「這裡過了，macOS 還沒」，合併也不會等。

## What Changes

- `.claude/.idd/repo.json` 多一個選填的欄位 `platforms`：合併前必須通過的平台，可以附上遠端 check 的名稱。沒有這個欄位的 repo，合併照舊。
- CI 閘門的紀錄與存檔寫明在哪個平台跑。
- close stage 合併或推送前，對每個平台找綁在目前 commit 上的證據：issue 上的閘門紀錄，或指定的 check。缺一個就停，原因寫 `waiting for <平台>`。
- PR 正文列出每個平台：通過、沒過、還沒有，以及要在那裡跑什麼。沒有這個欄位的 repo，正文有一行寫 commit 在哪個平台測過；雲端沒有設定 `ci.command` 時，兩種 repo 的正文都寫明沒有跑本機 CI。
- direct-commit 推上去之前別台機器看不到 commit，所以清單有別的平台時，`init` 一開始就說這條 path 做不完、要開 PR。
- rest run 不接手還在等別的平台的 open PR。

## Non-Goals

接在 #903（每個停下的 run 都交付 PR）之後才做：

- 閘門沒過時也開 PR，以及在所有平台通過之前維持 draft。現在閘門回 1 仍然不開 PR，缺平台的 PR 也不是 draft。
- 閘門失敗時在 merge-base 多跑一次，把「base 也失敗」寫進回執。回執是 #903 的格式。
- GitHub 寫入不可用時的 `delivery pending`。

## Impact

- Affected specs: `local-ci-gate`, `idd-all-rest`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/platformname.py, plugins/issue-driven-dev/scripts/lib/platforms.py, plugins/issue-driven-dev/scripts/platform-evidence.py
  - Modified: plugins/issue-driven-dev/scripts/idd-ci-gate.sh, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/repo-settings.py, plugins/issue-driven-dev/scripts/lib/reposettings.py, plugins/issue-driven-dev/scripts/lib/openpr.py, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/close-stage-rerun.md

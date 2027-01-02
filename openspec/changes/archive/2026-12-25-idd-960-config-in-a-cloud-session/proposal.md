**GitHub-side tracker**: #960

## Why

在雲端 session 裡，`/idd-config init` 把使用者自己有權限的 repo 判成別人的，`validate` 把每一個 repo 都說成有問題，origin 是 git 代理時 `show` 與 `which` 認不得。原因是 `gh repo view` 走 GraphQL，在那裡被封鎖，而錯誤被當成答案。

## What Changes

- `init` 的偵測改走 REST，判斷和本機相同；讀不到 repo 或看不到權限時停下，不寫檔。
- `init` 寫檔之前先說設定會不會留到下一個 container；target 就是 origin 時不建檔。
- `validate` 對沒有接到 session 的 repo 說沒有檢查。
- `init` 不印 origin 的網址；讀不出 `OWNER/REPO` 就停。寫別人 repo 設定的區塊自己帶 target。
- `show`、`which`、`validate` 說 target 從哪裡來（`find-idd-config.sh repo --source`）。
- git 追蹤的舊路徑設定檔留在原處：不印遷移說明，`migrate-idd-config.sh` 不搬，CI gate 改說手動複製。
- `find-idd-config.sh` 在雲端把 git 代理的位址讀成 github.com 上的 repo，和 `origin-repo.py` 用同一條規則；`show` 與 `which` 呼叫它。

## Non-Goals

- 不把設定存到 repo 以外的地方，不加會改設定的子指令，不替人 commit。
- `idd-issue` Step 0.5.E 的同一段偵測不在這裡。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`
- `idd-config-lookup`
- `issue-attachments`
- `local-ci-gate`

## Impact

- Affected specs: `cloud-session-runtime`, `idd-config-lookup`, `issue-attachments`, `local-ci-gate`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/config-cloud/test.sh
  - Modified: plugins/issue-driven-dev/skills/idd-config/SKILL.md, plugins/issue-driven-dev/scripts/find-idd-config.sh, plugins/issue-driven-dev/scripts/origin-repo.py, plugins/issue-driven-dev/scripts/lib/gh_rest.py, plugins/issue-driven-dev/scripts/migrate-idd-config.sh, plugins/issue-driven-dev/scripts/idd-repo-map.sh, plugins/issue-driven-dev/scripts/idd-ci-gate.sh, plugins/issue-driven-dev/references/working-tree-writers.md, plugins/issue-driven-dev/CLAUDE.md, plugins/issue-driven-dev/scripts/tests/migrate-idd-config/test.sh, plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh, plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/find-idd-config/test.sh, plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh, plugins/issue-driven-dev/scripts/tests/cloud-session/fake-gh.py, plugins/issue-driven-dev/scripts/tests/cloud-session/text-check.py

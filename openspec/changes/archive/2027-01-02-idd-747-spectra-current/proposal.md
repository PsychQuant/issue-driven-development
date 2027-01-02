**GitHub-side tracker**: #747

## Problem

IDD 會安裝 Spectra 的指令，也認得桌面版，但從來不看它是不是舊的。桌面版裝了、用的卻是 npm 的指令時，除了 `/Applications` 加上只有 `spxa` 的那一種（#742 已經停下說明），沒有人會知道桌面版被擋在後面。

## Root Cause

- 沒有任何程式檢查 Spectra 的版本。preflight 只在找到的指令印不出 skill 內文時，請人自己更新。
- 規格 `spec-on-every-issue` 寫著無人值守的 run 不得執行 npm。那一條是為第一次安裝寫的，更新也被它擋住。

## Proposed Solution

- 新的 `scripts/spectra-current.sh`：只更新正在用的那一份，一天最多檢查一次，印一行，一律以 0 結束。
- npm 全域安裝的 `spxa`：安裝 npm 說出的那個版本，不用標籤；版本的第一個數字不同時只說一聲；新版印不出 skill 內文時裝回原來的版本。
- 桌面版：Homebrew 裝的、沒有開著、而且 Homebrew 的版本比 app 自己的新，才更新；其他情況只說有新版。
- 桌面版裝了而用的是 npm 的指令：多印一行，說明怎麼改用桌面版，不替人改連結。
- 契約第 1 步在決定要寫規格之後呼叫它一次；preflight 說要更新時，更新之後再問一次。
- `IDD_SKIP_SPECTRA_UPDATE=1` 整個關掉。

## Non-Goals

- 不更新沒有在用的那一份，也不更新專案自己的 `node_modules`、pnpm、Volta 或自己放的執行檔。
- 不自己管時限，也不收子程序：照 2026-12-17 在 #742 的決定，時限交給 Bash 工具。
- 不檢查 provenance：這個套件目前沒有 provenance 紀錄。
- `/idd-all` 在 Phase 0 問到 `update Spectra:` 時照舊停下，那裡不更新。
- Windows 在 #745。

## Success Criteria

- 用假的 `npm`、`brew`、`gh` 跑過每一種情況：每一次都以 0 結束，而且恰好一行 `→ spectra update:`。
- 新版跑不起來時，原來的版本回來了。
- 不歸 IDD 更新的那一份，磁碟上什麼都不建。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/spectra-current.sh, plugins/issue-driven-dev/scripts/tests/spectra-current/test.sh
  - Modified: plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/references/claude-code-remote-tools.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/skills/idd-plan/SKILL.md, plugins/issue-driven-dev/README.md, README.md, plugins/issue-driven-dev/CHANGELOG.md

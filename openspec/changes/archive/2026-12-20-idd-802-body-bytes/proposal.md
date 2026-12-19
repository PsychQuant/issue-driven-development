**GitHub-side tracker**: #802

## Why

Bash 工具跑的是使用者的 shell，macOS 預設 zsh。zsh 的 `echo` 會解讀參數裡的反斜線：`\nu` 變成換行，`\cdot` 讓後面的內容整段消失。`idd-all-chain` 補寫審計段落、`idd-clarify --status` 更新一列時，正文都經過 `echo "$VAR"`，含 LaTeX 的正文會被寫壞或截斷。`idd-clarify` 組出新正文的步驟也只有一句註解，沒有寫出來。

## What Changes

- 新增 `scripts/issue-body.py`：`insert-audit`（`idd-all-chain`）與 `clarity-status`（`idd-clarify` Step 5b）讀整份正文、只改該改的地方、印出整份新正文。
- `idd-clarify` Step 3 不再把 gh 的 stderr 混進正文；Step 6 寫明 scan mode 怎麼組新正文。
- skill、reference 與 rule 裡 `echo "$VAR" |` 全部改成 `printf '%s\n' "$VAR" |`，由 suite 掃描。

## Non-Goals

- `idd-diagnose` Step 0.5：#322 已改成 `printf` 加 `clarity-gate.py`，這裡只加 zsh 下的測試。
- 審計段落插在哪裡不變，只多一條：緊接在一行文字下面的 `---` 是那一行的底線（setext 標題），不當成分隔線。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`: 新增一條 requirement。

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/issue-body.py`
  - New: `plugins/issue-driven-dev/scripts/tests/issue-body/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-clarify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-comment/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-config/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/agent-routing.md`
  - Modified: `plugins/issue-driven-dev/references/cross-repo-cwd.md`
  - Modified: `plugins/issue-driven-dev/references/external-agent-delegation.md`
  - Modified: `plugins/issue-driven-dev/references/pr-flow.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

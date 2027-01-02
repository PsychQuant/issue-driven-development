**GitHub-side tracker**: #422

## Problem

還沒回答的 Clarity 列要使用者自己讀表、自己組 `--status` 指令，或用散文回答。`/idd-clarify` 掃描完只印指令，`/idd-diagnose` 的閘門只拒絕並印同樣的指令。

## Root Cause

- 問使用者不是任何一個步驟的工作。Choice-First（#190）只是文字規範，執行路徑上沒有東西會走到它。
- 寫回一次只能改一列：帶多個 `--status` 只有最後一個生效；第二個 `### Clarity Surface` 區塊的列沒有列號可以指，閘門卻會擋它。

## Proposed Solution

照維護者 2026-12-17 的決定：

- 新增 `scripts/clarity-rows.py`：`list` 列出閘門算作未解決的列，`apply` 一次寫回多列，全有或全無。`--status` 是 `apply` 的薄包裝，可以帶多個。
- 有人在場時，三個地方用選項框問：`/idd-clarify` 掃描之後、`/idd-issue` 委派它的時候、`/idd-diagnose` Step 0.5。每列一題，每輪最多 4 題，每題都有「稍後」。
- 閘門的第一個區塊列出要問的列、以 10 結束，不放行；第二個區塊寫回答案，再用原本的閘門判一次。「稍後」維持未回答，照樣拒絕。
- 有沒有人在場，看 run 工作的資料夾（`--cwd`）與 session 的資料夾，任何一處有標記就不問，分不出來也不問；`/idd-all` 另外把 `UNATTENDED MODE` 傳給 `/idd-issue` 與 `/idd-diagnose`。
- 寫回時只把正文原本就有的 `@login` 告訴 `gh-egress.sh`，答案新加的照樣被擋。
- 怎麼問只寫在 `references/clarity-questions.md`；沒有人能回答的前提寫在 `references/unattended-contract.md`。

## Non-Goals

- 無人值守的行為不變，`scripts/clarity-gate.py` 的判定不改；它的拒絕訊息改用整份正文的列號，也就是 `--status` 收的那一個。
- 不新增狀態，不讓「稍後」放行。
- 不改 `### Clarity Surface` 表的欄位；選項仍由模型從問句推出。

## Success Criteria

- 有人在場、有未回答的列時，Step 0.5 的區塊以 10 結束並列出每一列；全部選「稍後」時以 1 結束，正文沒有變。
- 無人值守，或對 repo 沒有寫入權時，Step 0.5 的結束碼、輸出與訊息和單獨執行閘門逐字相同。
- 一份答案檔裡有一筆對不上時，什麼都不寫。

## Impact

- Affected specs: `idd-clarify`, `idd-diagnose-clarity-gate`, `choice-first-decision-rendering`, `gh-egress-call-sites`（只有 helper 的名稱）
- Affected code:
  - New: plugins/issue-driven-dev/scripts/clarity-rows.py, plugins/issue-driven-dev/references/clarity-questions.md, plugins/issue-driven-dev/scripts/tests/clarity-rows/test.sh
  - Modified: plugins/issue-driven-dev/scripts/issue-body.py, plugins/issue-driven-dev/scripts/clarity-gate.py, plugins/issue-driven-dev/scripts/lib/unattended-state.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/tests/unattended-state/test.sh, plugins/issue-driven-dev/skills/idd-clarify/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, plugins/issue-driven-dev/references/unattended-contract.md, plugins/issue-driven-dev/references/third-party-target.md, plugins/issue-driven-dev/MANIFESTO.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/clarity-gate/test.sh, plugins/issue-driven-dev/scripts/tests/clarity-block-and-row/test.sh, plugins/issue-driven-dev/scripts/tests/issue-body/test.sh, plugins/issue-driven-dev/scripts/tests/self-contained-gates/test.sh, plugins/issue-driven-dev/scripts/tests/skill-arg-parsing/test.sh, plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv

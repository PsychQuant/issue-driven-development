**GitHub-side tracker**: #515

## Problem

主 session 有時把一張 issue 的工作（診斷、實作、修 verify 找到的問題）交給另一支 agent。那支 agent 用哪個 model 沒有規則：派的時候不寫 `model`，就由 Claude Code 的預設決定，和主 session 不同時也沒有任何提示。

唯一的規則是 #205 那一條，它是為 reviewer 與平行調查寫的：`IDD_AGENT_MODEL`，沒有設就是 `opus`。`spectra-apply` 的 `[P]` task 是在做實作，參考複本卻寫成照這一條。

## Root Cause

- `references/parallel-orchestration.md` 只有一句話，把派出去的每一支 agent 當成同一類。
- 呼叫 `spectra-apply` 的地方沒有說 `[P]` task 用哪個 model，Spectra 自己的 skill 也沒有寫。
- `/idd-all` 的報告沒有寫派過幾支這樣的 agent、用哪個 model，所以看不到成本。

## Proposed Solution

照維護者 2026-11-13 的決定：

- `references/parallel-orchestration.md` 改成一節「Dispatch model」，有兩份封閉的清單。只讀、只回報的 agent 照 #205；代替主 agent 做事的 agent 用主 session 當下的 model 家族。
- 呼叫 `spectra-apply` 的三個地方寫明 `[P]` task 屬於第二份清單；五個 skill 連到這一節。
- 派出時說一句用哪個 model；主 session 換了 model 時說哪幾支還在用舊的，讓它們跑完。
- `/idd-all` 的四份報告樣板與 `/idd-all-chain` 的報告多一行 `Agents:`。

## Non-Goals

- 不加另一個設定來固定這類 agent 的 model。
- 不帶 `effort`。
- 不改 `/idd-verify` 的 reviewer 與 diagnose fan-out 的規則。
- 不寫程式在派出之前檢查；這是 agent 照著做的文字。

## Success Criteria

- 兩份清單沒有重複的項目，reviewer 與平行調查不在第二份。
- 呼叫 `spectra-apply` 的地方都說明 `[P]` task 用哪個 model。
- 四份報告樣板都有 `Agents:` 一行，meeting 的報告沒有。

## Impact

- Affected specs: `parallel-orchestration`
- Affected code:
  - New: (none)
  - Modified: plugins/issue-driven-dev/references/parallel-orchestration.md, plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/references/spectra-skills/spectra-apply/SKILL.md, plugins/issue-driven-dev/references/spectra-skills/spectra-archive/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md, plugins/issue-driven-dev/skills/idd-implement/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/dispatch-model/test.sh

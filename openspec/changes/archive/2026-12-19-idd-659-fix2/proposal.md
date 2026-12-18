**GitHub-side tracker**: #659

## Why

change `idd-659-close-stage-reuses-ci-pass` 讓閘門把結果寫進 `.claude/.idd/state/`，條件是那個資料夾已經存在。但沒有任何東西保證 repo 的 ignore 規則涵蓋這個資料夾：`idd-all` 只寫「請確認」。在沒有忽略它的 repo，run-state 在 Phase 6 被刪掉之後，`idd-ci-gate-<sha>.json` 會留下來成為未追蹤的檔案，下一次 PR mode 的 run 會停在「工作樹要乾淨」。

## What Changes

- 閘門寫結果之前先問 `git check-ignore`：git 不會忽略那個檔就不寫。close stage 讀不到結果時照舊自己跑閘門，所以只是少省一次，不影響判定。
- `references/working-tree-writers.md` 的 `.claude/.idd/state` 那一列加上閘門。

## Non-Goals

- 由閘門或 close stage 替 repo 加 ignore 規則。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 「The gate stores its result beside the run state」多一個寫入條件。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/references/working-tree-writers.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`

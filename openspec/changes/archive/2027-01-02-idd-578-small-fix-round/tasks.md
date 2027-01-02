## 1. 測試

- [x] 1.1 Example「when a round is a small-fix round」「from which round the size is counted」「which seats a small-fix round has」「what asks for a full round」「what the report says of the round」：新的 suite `verify-small-fix`；驗證：改動之前失敗
- [x] 1.2 Example「what the prompts of a small-fix round hold」：`verify-round` suite 的 `prompts.sh`，同一組檢查用在兩種輪；驗證：改動之前失敗
- [x] 1.3 Example「what the gate makes of the report」：`verify-gate` suite；`verify-gate.py` 不改，這一項在改動之前就通過，用來守住它
- [x] 1.4 等待清單與 Step 2.5a 的清單在兩種輪都點名每一席：`verify-findings-presence` suite；驗證：改動之前在小修正輪失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A round after a small fix has fewer seats」的條件與大小：`verifyhistory.py` 的 `small_fix`，以及讀回報告的形狀、席位數與出處；驗證：`verify-small-fix` suite
- [x] 2.2 [after: 1.1] 同一條 requirement 的 `shape`、`seats` 與報告裡的那一行：`verify-round.py`；驗證：`verify-small-fix` suite
- [x] 2.3 [after: 1.2] requirement「A program writes the prompt of each Claude seat」與「The review rules reach a seat in its prompt」：`reviewrules.py` 的 `fix-check` 與 `verify-round.py` 的 `lens-prompt`；驗證：`verify-round` suite
- [x] 2.4 [after: 1.4] `skills/idd-verify/SKILL.md`：呼叫 `shape`，席位一律由 `seats` 取；驗證：`verify-findings-presence`、`cross-block-vars`、`block-values` suite
- [x] 2.5 [after: 2.2] `references/verify-round.md`〈小修正輪〉、`fix-rounds.md`、`config-protocol.md`、`verify-profiles.md`、`usecase-routing.md` 與 `docs/commands.md`；驗證：與程式對照過

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2, 2.3, 2.4, 2.5] `CHANGELOG.md` 寫明；驗證：文字與程式一致

**GitHub-side tracker**: #805

## Why

`idd-805-clean-sent-elsewhere` 的新規則在所有 repo 都生效，但它沿用了歸檔附近那條規則的比對方式：`git`、`clean`、帶 `x` 或 `X` 的旗標只要出現在整行的任何地方就算。交付前的檢查發現這會擋下與 git clean 無關的指令，例如 `cd app && git pull && ./gradlew clean build -x test`、`cd app && git status && make clean && curl -X POST …`。另外，規格裡「git-clean as a program name」的 Scenario 仍寫不在歸檔附近時一律放行，與新規則矛盾。

## What Changes

- 不在歸檔附近時，`git`、`clean` 與旗標要出現在同一個指令裡（flat text 以 `;`、`&`、`|`、括號、反引號、換行切開的一段）；換目錄的字仍然是整行任何地方都算。歸檔附近的規則不變，仍讀整行。
- 同一段裡的字仍不歸屬到指令：`cd repo && git log -x --grep clean` 會被擋。
- 限制清單 (a) 加一項：旗標從另一個指令傳進來的寫法（`echo -fdx | xargs git clean`）擋不到。
- 「git-clean as a program name」的 Scenario 改成與新規則一致。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `correction-archive`

## Impact

- Affected specs: `correction-archive`
- Affected code:
  - Modified: `plugins/issue-driven-dev/hooks/archive-read-guard.py`, `plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`

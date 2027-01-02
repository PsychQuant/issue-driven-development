# SKILL.md 的 bash 區塊自己帶值（dev 蒸餾，canonical 在 plugin 層）

> **Canonical**：`plugins/issue-driven-dev/references/self-contained-blocks.md`（#414）。本檔是開發 IDD 時的常駐提醒。

- 每次 Bash 呼叫都是新的 shell。寫或改 SKILL.md 的 bash 區塊時，不讀別的區塊設的變數：值用單引號 placeholder 寫在區塊開頭，交給 `scripts/block-values.py` 檢查。
- `scripts/tests/cross-block-vars/limits.tsv` 的數字只准減少；新增的區塊不得讓它變大。只有掃描看得到更多寫法時重新量，數字可以因此變大，原因寫在那一行的註解。

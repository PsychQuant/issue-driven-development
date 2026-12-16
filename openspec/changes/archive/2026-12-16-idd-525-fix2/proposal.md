**GitHub-side tracker**: #525

## Problem

#525 的 verify 第 2 輪（2026-11-13，審查 `6ed8dec..c00b876`）留下一項 MEDIUM 與三項 LOW，PR #536 搬到目前的 main 之後仍然成立：

- 判斷規則的第 3 步只看「提到之後、同一個子句裡有沒有『不算』這類說法」，不看那句說明講的是不是提到的那件事。一句話把開著的 change 列回去，後面不加標點、接一句講別件事的「不算」，就被判成說明。
- 凡是 change 開頭的字都算提到，所以 changed、changelog 會讓無關的句子被判成列入。
- 兩個右括號這兩個切點，表裡沒有任何一列會因為它們而改變答案。
- 規則與 `idd-comment` 都只寫「從 spectra-discuss 中途呼叫要帶 `--resume-spectra`」，沒有寫由誰帶；執行的模型可能讀成「我知道現在是討論中途，所以自己補上旗標」，與「不從對話推斷」衝突。

## Root Cause

第 3 步只規定了「不算」出現的位置（在提到之後、同一個子句裡），沒有規定它與提到之間可以有什麼；第 2 步用字首比對，沒有限定是整個字。第 1 輪修正時切點是逐一加進去的，沒有逐一確認表裡有列會因為它改變答案。旗標由誰帶，維護者的決定寫的是使用者自己帶，但沒有寫進規則與 skill。

## Proposed Solution

- 第 3 步：「不算」這類說法要接回提到的地方才算說明：兩者之間只能有空白與 `in`、`the`、`repository`、`are` 這四個字。中間夾著別的字（例如一句講別件事的話），就不是說明。
- 第 2 步：只有整個字 `change`、`changes`、`Change`、`Changes` 算提到；`changed`、`changelog` 這類較長的字不算。
- Example 的表加六列（第 30 到 35 列）：兩列是第 2 輪的 MEDIUM 寫法（英文、中文），兩列是 changed、changelog，兩列在右括號 `)`、`）` 切開之後才判成列入。說明段寫明每一組列為什麼存在。
- 規則與 `idd-comment` Step 0.7 下方那一行寫明旗標由使用者帶，執行 skill 的模型不從對話自己補上；requirement「Conversation context does not turn the spectra bridge on」與它的 Example 加上這一點，suite 加四個檢查。規則中 #524 那一句也改成「使用者重跑時帶」。

## Non-Goals

- 第 2 輪報告的 Proposed Correction（comment 6842888528 裡講兩個右括號的那一句）不在這個 change：它是 GitHub 上的 comment，不是 repo 的檔案。
- 把三句說明裡「開著的 change 不算」的附註拿掉、改成完全不提（第 2 輪 dashboard 的建議）：維護者這次選的是修判斷規則。
- 中文以外的說法、規則沒有列出的同義詞：照舊認不出來，規格已寫明。

## Success Criteria

- 第 2 輪重現的兩種寫法（「Open Spectra changes turn it on and the legacy path does not count」與對應的中文）判成列入；第 1 到 29 列的答案不變；三句實際的說明（task 描述、CLAUDE.md、README）仍判成沒有列入。
- 把第 3 步換回第 2 輪的寫法、把第 2 步換回字首比對、拿掉任一個右括號切點、拿掉 `in`／`the`／`repository`／`are` 任一個字，各至少有一列失敗。
- `spectra-bridge-detect` 在 bash 5、macOS 內建的 bash 3.2、`LC_ALL=C` 之下都通過；讀到這些檔的 suite、spec-change、skill-arg-parsing 通過。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spectra-bridge-detection`: 判斷規則的第 2、3 步收緊；旗標由使用者帶。

## Impact

- Affected specs: spectra-bridge-detection（MODIFIED requirement「Open Spectra changes do not turn the spectra bridge on」與「Conversation context does not turn the spectra bridge on」）
- Affected code:
  - Modified: plugins/issue-driven-dev/rules/spectra-bridge.md
  - Modified: plugins/issue-driven-dev/skills/idd-comment/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/spectra-bridge-detect/test.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md

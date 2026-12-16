## 1. 測試先行

- [x] 1.1 判斷規則的第 2、3 步照規格改寫：依 requirement「Open Spectra changes do not turn the spectra bridge on」的 Example「which wordings list open changes as a signal」，suite spectra-bridge-detect 從主規格讀這張表（35 列），逐列執行規則；提到只認整個字 change／changes，「不算」與提到之間只能有空白與 in、the、repository、are。驗證：把第 3 步換回第 2 輪的寫法、把第 2 步換回字首比對、拿掉任一個右括號切點、拿掉四個字的任一個，各至少有一列失敗。
- [x] 1.2 旗標由誰帶有檢查：依 requirement「Conversation context does not turn the spectra bridge on」的 Example「what the rule and the skill say about conversation context」，規則那一行要有 The user gives 與 does not add it from the conversation，idd-comment 那一行要有「由使用者帶」與「不從對話自己補上」。驗證：改規則與 skill 之前，這四個檢查失敗。

## 2. 規則與 skill

- [x] 2.1 rules/spectra-bridge.md 第 41 行與 skills/idd-comment/SKILL.md Step 0.7 區塊下方那一行，就地補上旗標由使用者帶、模型不從對話自己補上；規則中 #524 那一句改成使用者重跑時帶。規則的行數不變。驗證：1.2 通過；bridge-path 與 spectra-bridge-topic 通過。

## 3. 收尾

- [x] 3.1 CHANGELOG：PR #536 的條目從已發布的 [4.1.0] 搬到 [Unreleased]，照這一輪的內容補寫。驗證：相對於 main，git diff 只有新增行，而且都在 [Unreleased] 段。
- [x] 3.2 跑 spectra-bridge-detect（bash 5、bash 3.2、LC_ALL=C）、讀到改過的檔的 suite、spec-change 與 skill-arg-parsing。驗證：結束碼都是 0。

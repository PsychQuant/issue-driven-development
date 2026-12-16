## 1. 測試先行

- [x] 1.1 判斷規則照規格改寫：依 requirement「Open Spectra changes do not turn the spectra bridge on」的 Example「which wordings list open changes as a signal」，suite spectra-bridge-detect 讀主規格的表（38 列），「不算」只取消它接著的提到，英文不分大小寫。驗證：把第 3 步換回以子句為單位、大小寫換回只認首字母，各至少有一列失敗；右括號切點單獨拿掉不會有列失敗，規格寫明原因。
- [x] 1.2 鐵律的例外有檢查：依 requirement「Conversation context does not turn the spectra bridge on」的 Example「what the rule and the skill say about conversation context」，鐵律要寫「主題是空的」與「不印 resume prompt」。驗證：改 skill 之前這兩個檢查失敗。

## 2. skill

- [x] 2.1 skills/idd-comment/SKILL.md 的鐵律「Spectra context 不可靜默忽略」補上主題是空的時的例外，判定仍由 Step 0.7 決定。驗證：1.2 通過。

## 3. 收尾

- [x] 3.1 CHANGELOG 的 [Unreleased] 條目（#525）補寫這一輪。驗證：相對於 main，git diff 只有新增行。
- [x] 3.2 跑 spectra-bridge-detect（bash 5、bash 3.2、LC_ALL=C）、讀到改過的檔的 suite 與 spec-change。驗證：結束碼都是 0。

## 1. suite

- [x] 1.1 拿掉判斷規則的函式與讀表的迴圈；依 requirement「The three sentences that list the bridge signals are pinned verbatim」的 Example「the three sentences that list the bridge signals」，逐字釘住三句，不一致時失敗並說明要由人審查、更新釘選。測試檔帶標記 spec-example: spectra-bridge-detection / the three sentences that list the bridge signals。驗證：README 那一句改一個字時 suite 失敗，訊息如上。

## 2. 收尾

- [x] 2.1 CHANGELOG 的 [Unreleased] 條目（#525）改寫成逐字比對。驗證：相對於 main，git diff 只有新增行。
- [x] 2.2 跑 spectra-bridge-detect、spec-change、skill-arg-parsing 與讀到改過的檔的 suite。驗證：結束碼都是 0。

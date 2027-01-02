## 1. 測試

- [x] 1.1 Example「what is shown of a run that did not finish」與「which engine gets a folder for its results」：`verify-round` suite 的 `checkpoint.sh`；驗證：加上程式之前失敗
- [x] 1.2 Example「when a kept round is gone on with」與「what starts a round from the beginning」：同一個檔，逐列做出那一輪再問；驗證：加上程式之前失敗
- [x] 1.3 Example「what becomes of a round's directory」新增的一列：同一個檔；驗證：加上程式之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「An engine run that did not finish leaves partial results, not a report」：`verify-round.py partial` 與 `lib/enginerecords.py`；驗證：`verify-round` suite 0 失敗
- [x] 2.2 [after: 1.2] 同一條 requirement：`verify-round.py resumable`；驗證：`verify-round` suite 0 失敗，並用 parallel-ai-agents 2.27.0 的引擎加替身席次走過一次中斷與接續
- [x] 2.3 [after: 1.1, 1.3] requirement「A round's files live in a directory of their own until the round ends」：`idd-verify` 帶 `checkpointDir`，引擎沒有跑完的一輪留著；驗證：`verify-round` suite 0 失敗
- [x] 2.4 [after: 2.1, 2.2] `idd-verify` 的引擎段落、〈引擎開始後沒有跑完〉與 `idd-all` 的說明；驗證：`verify-round` 與 `idd-all-phase4-count` suite 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.4] `references/verify-round.md`、`README.md` 與 `CHANGELOG.md` 寫明同一套規則；驗證：文字與程式一致

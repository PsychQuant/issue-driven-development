## 1. 測試

- [x] 1.1 Example「which runs without an answer keep the cluster branch in the clone」與「when a chained issue counts as verified」：`run-route` suite 跑 chain 的分派區塊；驗證：改動之前失敗
- [x] 1.2 Example「what Phase 2 says when it cannot read which Diagnosis is the newest」：`diagnosis-resume` suite 跑兩個區塊；驗證：改動之前失敗
- [x] 1.3 Example「what Phase 3b does with what is asked for after the change」：`spectra-resume` suite 檢查封存時間與 `idd-all` 的兩列文字；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「An open security vulnerability keeps the cluster branch in the clone」與「A chained issue counts as verified only when the gate says so」：`chain-outcome.sh`、`current_status_splice.py phase`、chain 的 Phase 2 到 Phase 4、`chain-flow.md`；驗證：`run-route` suite
- [x] 2.2 [after: 1.2] requirement「A diagnosis that posted nothing ends the run」：`idd-all` Phase 2 與 `diagnosis-resume.py newest`；驗證：`diagnosis-resume` suite
- [x] 2.3 [after: 1.3] requirement「A continued issue keeps its Spectra change and starts with the open rows」：`spectra-resume.sh` 與 `idd-all` Step 3b.0.6；驗證：`spectra-resume` suite

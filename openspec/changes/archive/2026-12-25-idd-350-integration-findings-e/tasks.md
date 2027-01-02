## 1. 測試

- [x] 1.1 Example「a step that lost its state or GitHub's answer stops」新增的兩列：`cloud-session` suite 在有 commit 的 branch 上跑 Step 0.6；驗證：改動之前降級
- [x] 1.2 Example「what idd-diagnose left behind」：`diagnosis-resume` suite 跑兩個區塊；驗證：改動之前失敗
- [x] 1.3 Example「what Phase 3b does with the change of the branch」：`spectra-resume` suite；驗證：改動之前文字檢查失敗
- [x] 1.4 Example「which rows keep the cluster branch in the clone」、「which verify FAIL lets a root go on」與「the queue after a sub-run of root 5 ended」：`run-route` suite；驗證：改動之前安全漏洞那幾項失敗
- [x] 1.5 Example「forest tree output for the scenario above」：`run-route` suite 跑最後報告的區塊，與規格的樣子比對

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A lost answer stops a cloud run」：Step 0.6；驗證：`cloud-session` 與 `checkout-keeps-ignored` suite
- [x] 2.2 [after: 1.2] requirement「A diagnosis that posted nothing ends the run」：`diagnosis-resume.py newest` 與 Phase 2；驗證：`diagnosis-resume` suite
- [x] 2.3 [after: 1.3] requirement「A continued issue keeps its Spectra change and starts with the open rows」：`spectra-resume.sh`、Phase 3a、Phase 3b；驗證：`spectra-resume` 與 `cloud-session` suite
- [x] 2.4 [after: 1.4, 1.5] requirement「An open security vulnerability keeps the cluster branch in the clone」與三條改到的 requirement：chain 的 Phase 2 到 Phase 4、`chain-flow.md`；驗證：`run-route` suite

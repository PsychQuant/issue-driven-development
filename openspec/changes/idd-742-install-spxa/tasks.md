新的測試寫在 `plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh`（用 `scripts/lib/assert-helpers.sh` 與 `scripts/lib/git-fixture-helpers.sh`；`node`、`npm`、`spxa` 都是測試裡的替身，不跑真的 npm）。每個 Example 的檢查上方有一行註解 `spec-example: spec-on-every-issue / <Example 標題>`。每個測試 task 都先寫測試、先看到它失敗，再做同一組的實作 task。

## 1. preflight 認得 spxa、寫出裝不起來的原因

- [x] 1.1 為 Example "preflight by write access and Spectra state" 新增的兩列（只有 `spxa` 時 `ready`、沒有規格目錄時 `init-openspec` 且訊息是 `spxa init`）與 Example "why Spectra cannot be installed here" 的十列寫測試；驗證：`bash plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh` 在 `spec-change.py` 還沒改時這些檢查失敗
- [x] 1.2 [after: 1.1] 改 `scripts/spec-change.py` 的 `preflight`：有 `spectra` 或 `spxa` 就往下，`init-openspec` 的訊息寫找到的指令；兩者都沒有（或 macOS 上桌面版已裝而沒有 `spectra`）時照 requirement "A missing Spectra command names its cause" 的順序判定原因，只有可以用 npm 安裝時帶 `"install": "npm"`；加上測試用的 `--platform` 與 `--appdir`；驗證：1.1 的檢查通過
- [x] 1.3 [after: 1.2] 改 `scripts/tests/spec-change/test.sh` 裡兩項檢查 `install-spectra` 訊息的測試，讓它們帶 `--platform darwin-arm64 --appdir <空目錄>`，不受這台機器有沒有桌面版影響；驗證：`bash plugins/issue-driven-dev/scripts/tests/spec-change/test.sh` 通過

## 2. 契約第 1 步：驗 status 與結束碼、同意後安裝

- [x] 2.1 [after: 1.2] 為 Example "status and exit that do not go together" 與 "the install step as written" 寫測試：從契約與 idd-all Step 3b.0 取出 preflight 區塊，以假的 `spec-change.py` 餵各種輸出與結束碼；以假的 `node`、`npm` 跑契約的安裝區塊與重跑 preflight；並檢查契約裡 npm 指令只出現在一個 bash 區塊、idd-all 與 idd-implement 把 `install-spectra` 交給那一步；驗證：測試在契約還沒改時失敗
- [x] 2.2 [after: 2.1] 改 `references/spec-wrapper.md` 第 1 步：區塊驗 status 與結束碼、印 `→ spectra install:`；表格與安裝的說明、安裝區塊；同樣的區塊改進 `skills/idd-all/SKILL.md` Step 3b.0，並改它的表格；`skills/idd-implement/SKILL.md` 的 preflight 那一句改成照契約安裝；驗證：2.1 的檢查通過，`bash plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh` 與 `scripts/tests/cloud-session/test.sh` 的結果與 main 相同

## 3. 呼叫 Spectra 的區塊在沒有 spectra 時用 spxa

- [x] 3.1 [after: 1.2] 為 Example "contract steps 3 and 4 with only spxa" 寫測試：PATH 上只有假的 `spxa`，跑契約第 3 步的查詢與第 4 步；另檢查 requirement "Every Spectra call takes spxa when spectra is absent" 列的每個區塊在第一次呼叫前選了指令；驗證：測試在區塊還沒改時失敗
- [x] 3.2 [after: 3.1] 改契約第 3、4 步、`skills/idd-plan/SKILL.md` 的查詢、`skills/idd-all/SKILL.md` Step 0.35、3b.0.5 與 tasks 路徑的區塊，並在契約第 1 步的安裝說明之後寫一句：文中的 `spectra` 子指令在只有 `spxa` 時用 `spxa`；同步 `scripts/tests/spec-wrapper-contract/test.sh` 裡逐字比對這些行的檢查；驗證：3.1 的檢查通過，spec-wrapper-contract 的結果與 main 相同

## 4. 收尾

- [x] 4.1 [after: 3.2] 在 `plugins/issue-driven-dev/CHANGELOG.md` 的 `## [Unreleased]` 底下寫一段，說明 preflight 認得 `spxa`、裝不起來時寫出原因、有人在場時同意後用 npm 安裝；驗證：內容檢查，該段提到 #742 且沒有承諾規格以外的行為
- [x] 4.2 [after: 4.1] 在 bash 5 與 `/bin/bash` 3.2 下各跑 spec-change、spec-wrapper-contract、spectra-install、cloud-session、git-fixture-isolation、skill-arg-parsing；驗證：新 suite 全過，git-fixture-isolation 的 drift guard 通過，其他失敗與 main（32bde3a2）相同
  - 實測（兩種 bash 都跑）：spectra-install 146/146、spec-change 971/971、cloud-session 332/332、skill-arg-parsing 145/145；spec-wrapper-contract 在 bash 5 是 322/322，在 3.2 是 319/322，失敗的三項（steps 3-4 印 attended）在 main 以 3.2 跑也是同樣三項
  - git-fixture-isolation：drift guard 通過；`test_every_fixture_suite` 在 correct-flow、correction-archive、in-place-correction 三個 suite 失敗，main 上同樣三個失敗（這三個 suite 單獨跑在 main 上就失敗：correct-flow 70 項、correction-archive 94 項、in-place-correction 2 項，與本 change 無關）
  - 另跑讀到改動檔案的 20 個 suite（bash 5）全過；plan-routing-consistency 與 30 個 suite 並行時 #451 的 INT 檢查失敗兩項，單獨重跑兩次都 74/74

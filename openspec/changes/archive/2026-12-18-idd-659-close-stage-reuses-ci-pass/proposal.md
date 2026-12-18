**GitHub-side tracker**: #659

## Why

`/idd-all` 對同一個 commit 跑兩次本機 CI：Phase 4.5 跑一次並貼出紀錄，`close-stage.py run` 在 merge 之前於 `ci_guardrail` 再跑一次。`scripts/ci.sh` 要跑 48 分鐘的 repo，每次合併為同一個 commit 花 96 分鐘。第二次也讓預設 branch 在這段時間被別的 session 推進的機會加倍，那正是 close stage 以「branch 落後」停下、unattended 多一輪 verify 而超過輪數上限的時候。

`ci_guardrail` 在 merge 的 process 裡跑閘門，理由是「別的步驟交過來的結果可能是另一個 commit 的」。這個理由針對 shell 變數或隨手指定的檔案成立；結果由閘門自己寫、綁定 commit 與指令時，不需要再完整跑一次。

準度不變：第二次檢查的是同一個 commit、同一個指令，只會因為不穩定的測試或機器狀態而不同，而現在的設計也沒有宣稱跑兩次能多抓到什麼。速度：每次合併省一輪 CI，預設 branch 可能移動的時間窗減半。

## What Changes

- 閘門的 `run` 以 pass、fail 或 timeout 結束（而且判定成立）時，自己把結果寫到 `<工作樹>/.claude/.idd/state/idd-ci-gate-<sha>.json`：commit、指令的 sha256、結果、開始與結束時間（UTC）。只在那個資料夾已經存在、是使用者自己的實體資料夾、不經連結時才寫；不建立資料夾，位置不由引數指定。
- close stage 在跑閘門之前先看自己的 run-state 資料夾裡這個 sha 的結果檔。封閉列舉的五個條件全部成立才沿用（當成閘門回 0）：一般檔案且不經連結；commit 相同；結果是 pass；結束時間不早於這次 run 開始、也不在未來；指令雜湊等於 `idd-ci-gate.sh status` 現在回報的。其餘一律照現在的做法跑閘門。
- `idd-all` Phase 4.5、Phase 5c 的說明改寫：同一個 commit 只跑一次，沿用不了時才再跑。

## Non-Goals

- 沿用 fail、timeout 的結果（不沿用；close stage 自己再跑，結果由那一次決定）。
- 由 skill 的 bash 區塊把紀錄路徑傳給 close stage。
- 把結果檔的位置寫進 run-state。位置由兩邊的程式各自從工作樹算出（就是 run-state 所在的資料夾），run-state 的格式不變；「是這次 run 的結果」以結束時間不早於 run-state 的建立時間來綁定。
- 清掉舊的結果檔（每個 commit 一個小檔，留在被 git 忽略的 state 資料夾）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `local-ci-gate`: 新增兩條：閘門把結果寫在 run-state 旁邊；close stage 沿用同一個 commit 與指令的 pass。

## Impact

- Affected specs: `local-ci-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-ci-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/lib/ghread.py`
  - Modified: `plugins/issue-driven-dev/scripts/close-stage.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/idd-ci-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-stage/fake-ci-gate.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

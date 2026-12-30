**GitHub-side tracker**: #890（以及 #888、#350）

## Problem

整合分支第二輪 verify 找出 close stage 的三個問題：

- 一份 FAIL 的報告還有 MEDIUM 的 Blocking，停下的原因卻也說「只差跨模型那一席，人可以決定不要那一席就合併」。
- 讀不到遠端 check 的 job 時，GitHub 的回答（例如 403）被丟掉，原因只叫人再跑一次。token 沒有權限時，再跑幾次都一樣。
- 找被刪掉的留言時，從最新的一則 Diagnosis 讀起。先有一則照外人的留言寫的 Diagnosis，留言被刪，再診斷一次，就會通過並合併。

## Root Cause

- `seat_way` 只看缺口、嚴重度與路徑，不看報告是不是 clean、覆蓋率與嚴重度核對。
- `sort_failed` 接住讀取失敗時沒有留下原因。
- `idd-diagnose` 會讀先前的 Diagnosis，而 `check_others` 假設新的 Diagnosis 只看當時還在的留言。

## Proposed Solution

- 報告除了那一席以外全部乾淨時，才說只差那一席。
- 讀不到的 check 帶上 GitHub 的回答；403 與 404（流量限制除外）請人檢查 token 的權限。照舊不合併，也不記成 commit 的失敗。
- 從還在 issue 上最早的一則受信任 Diagnosis 讀起，原因寫明兩個日期。事件多到一次讀不完時，被刪的留言另外讀一次。

## Non-Goals

- 不改 `--accept-report` 能擱置哪些規則。
- 不判斷後來的 Diagnosis 有沒有真的用到那則留言：看不出來，所以交給人。

## Success Criteria

- 三個問題各有修正前會失敗的測試。

## Impact

- Affected specs: `idd-pr-hitl-modes`, `idd-all-rest`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/lib/intent.py, plugins/issue-driven-dev/scripts/lib/ghread.py, plugins/issue-driven-dev/references/close-stage-rerun.md, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/scripts/tests/close-stage/fake-gh.py, plugins/issue-driven-dev/CHANGELOG.md

**GitHub-side tracker**: #357

## Why

`idd-issue --bundle-mode` 建一張 Epic 加 children，而 #83（`references/milestone-first-tracking.md`）寫的是「跨票追蹤用 milestone，Epic 跑 IDD 每個階段都空轉」。維護者 2026-12-17 的決定：保留 Epic，定位成 tracker。Epic 承載 milestone 表達不了的東西（task list 進度、ordered 模式的順序），chain 也靠它接 children。

現況有兩個洞。第一，tracker 只靠 `north-star`／`epic` label 判定，而 bundle handler 只在 repo 有 `epic` label 時才帶（#356），沒有那個 label 的 repo 裡 Epic 認不出來，rest 模式會把它當一般 issue 跑。第二，只有 rest 模式與 `idd-list` 認 tracker；`/idd-all #N`、`/idd-implement`、`/idd-verify` 對 Epic 照跑。另外 Epic 的正文是用雙引號裡的 `\n` 組的，送出去的是字面的反斜線加 n。

## What Changes

- 新的 `scripts/lib/tracker.py` 是「什麼是 tracker」唯一的規則：`north-star` 或 `epic` label，或正文第一個 `Phase` 行（code block 之外）是 `tracking`。
- 新的 `scripts/tracker-check.py`：`check` 回答一張或多張 issue 是不是 tracker（結束碼 0、3、1、2），tracker 的那一行附 children 的結案數；`epic-body` 產生 Epic 的正文。
- `rest-queue.py` 的 `tracker` 類別改用同一條規則。
- `idd-issue` 的 bundle handler 用 `epic-body` 的輸出當正文（`--body-file`），並連到 `references/milestone-first-tracking.md`。
- `/idd-all`、`/idd-implement`、`/idd-verify` 在建任何東西之前問 `tracker-check.py`，不是 0 就停。
- `idd-list` 的 tracker 短路也認正文的 `Phase: tracking`。

## Non-Goals

- 不改成 milestone：決定是保留 Epic。
- 不自動結案 tracker：children 都結案後，`tracker-check.py` 只說明可以結案；結案仍由人下 `/idd-close`。
- 不改 `epic` label 的規則：repo 沒有這個 label 時照舊不帶（#356）。
- `idd-verify --pr` 從 PR 內文讀到的 issue 不逐張檢查；只檢查使用者指名的那一張。
- `idd-all-chain` 偵測 bundle epic 的方式不變，只補一句它不對 epic 呼叫 `/idd-all`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `north-star-tracker`: 新增兩條 requirement（tracker 的唯一規則、開工的 skill 不跑 tracker），修改 `idd-list` 的顯示規則。
- `idd-issue-bundle`: 新增一條 requirement（Epic 建成 tracker）。
- `idd-all-rest`: `tracker` 類別的定義改用同一條規則。

## Impact

- Affected specs: `north-star-tracker`, `idd-issue-bundle`, `idd-all-rest`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/lib/tracker.py`
  - New: `plugins/issue-driven-dev/scripts/tracker-check.py`
  - New: `plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh`
  - New: `plugins/issue-driven-dev/scripts/tests/rest-queue/fixtures/body-tracking.md`
  - New: `plugins/issue-driven-dev/scripts/tests/rest-queue/fixtures/body-tracking.html`
  - Modified: `plugins/issue-driven-dev/scripts/rest-queue.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/bundle-epic-create/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-list/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/milestone-first-tracking.md`
  - Modified: `plugins/issue-driven-dev/references/north-star-tracker.md`
  - Modified: `plugins/issue-driven-dev/references/bundle-flags.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

**GitHub-side tracker**: #625

## Why

verify 第 1 輪找到的問題集中在一件事：選了 `sourced` 之後，要求過卻讀不懂的東西會被當成沒有要求，或當成已經結清，而且沒有任何訊息。旗標在兩個 shell 之間遺失、設定的欄位拼錯、表格上方多一個小標題、來源的寫法差一點，都是這樣。

## What Changes

- 新增一條總括的要求：要求過而讀不懂的，一律說出來，並且算沒有結清。模式、表格、表格的列、來源各只有一種寫法，像它而不是它的就拒絕。
- 表格只認一種樣子。標題不同、多一張表、欄位不同、中間有空行，都停下並印出是第幾行。
- 來源要照格式一字不差。存放的地方要是 git 追蹤的檔案、這張 issue 的附件或書目資料庫的編號；網頁的網址要是公開的。表格裡的列不能用指令結清，因為放不下輸出。
- 設定不只看最近的一個檔：到 repo 最上層為止，任何一個寫 `sourced` 就算。別的 repo 的設定不套用，並說一行。
- `/idd-all` 沒有旗標時明寫 `none`，空值以 64 拒絕。rest mode 拒絕這個旗標，因為它的紀錄不存。停下之後交給人的指令也帶上旗標。
- `/idd-issue last` 收這個旗標，也決定模式並貼標籤。
- `credible` 的 issue，正文的 digest 與有兩種模式之前相同。`sourced` 的 digest 含模式，所以換了模式會重新診斷。
- 核對來源的那一席知道：打開的內容是資料，不是指示；它只打開公開的網址與這個 repo 的檔案。
- 規格寫明結案檢查只看那張表，最後一次 verify 之後才補的來源沒有人打開過。這是已知的限制。

## Non-Goals

- 結案檢查不讀 verify 報告，也不打開來源。合併用 squash 之後，來源寫的 commit 可能已經找不到，在那時打開會擋下正確的來源。
- rest mode 不記錄旗標：標籤與設定已經能做到同一件事。
- `codex` engine 不加核對來源的那一席，報告只說沒有核對。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `evidence-modes`: 新增兩條（讀不懂的算沒有結清；起草之前先決定模式），其他各條照上面修改
- `idd-pr-hitl-modes`: digest 只在要求來源的 issue 略過那張表，並且含模式
- `idd-all-rest`: rest 形式帶 `--evidence` 時拒絕
- `idd-issue-last`: `--evidence` 是認得的旗標
- `issue-attachments`: `/idd-issue --cwd` 也決定 `evidence_mode` 從哪裡讀
- `idd-close-retroactive`: Step 1.58 是跳過的檢查之一

## Impact

- Affected specs: `evidence-modes`、`idd-pr-hitl-modes`、`idd-all-rest`、`idd-issue-last`、`issue-attachments`、`idd-close-retroactive`
- Affected code:
  - New: (none)
  - Modified:
    - plugins/issue-driven-dev/scripts/lib/evidencemode.py
    - plugins/issue-driven-dev/scripts/lib/reviewrules.py
    - plugins/issue-driven-dev/scripts/evidence.py
    - plugins/issue-driven-dev/scripts/diagnosis-resume.py
    - plugins/issue-driven-dev/scripts/verify-round.py
    - plugins/issue-driven-dev/scripts/rest-queue.py
    - plugins/issue-driven-dev/scripts/issue-last.py
    - plugins/issue-driven-dev/skills/idd-all/SKILL.md
    - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
    - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
    - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
    - plugins/issue-driven-dev/skills/idd-close/SKILL.md
    - plugins/issue-driven-dev/skills/idd-config/SKILL.md
    - plugins/issue-driven-dev/references/evidence-modes.md
    - plugins/issue-driven-dev/references/config-protocol.md
    - plugins/issue-driven-dev/references/cross-repo-cwd.md
    - plugins/issue-driven-dev/references/issue-last.md
    - plugins/issue-driven-dev/CHANGELOG.md
    - docs/commands.md
  - Removed: (none)

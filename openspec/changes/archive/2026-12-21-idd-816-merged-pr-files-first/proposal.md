**GitHub-side tracker**: #816

## Why

在 marketplace host 結案時，`idd-close` Step 6.5 把候選收窄到「引用這張 issue 的 commit 碰到的 plugin」（#574）。commit 來自本機工作樹的 `git log --grep="#N"`。本機 branch 沒有這張 issue 的 commit 時（PR 在 GitHub 上 squash 合併、本機預設 branch 沒更新、feature branch 也沒 checkout）有兩個後果：查不到 commit，退回「每個 plugin 都算」，多問一次不必要的同步；或者剛好有一個更早的 commit 只是提到這個號碼，它被當成證據，沒碰到 plugin 就安靜略過同步，而這張 issue 真正的 commit 可能碰了 plugin。另外這個查法沒有詞界，`#31` 也會找到 `#310`。

## What Changes

- `scripts/marketplace-members.py scan` 新增 `--github-repo R`（issue 所在的 repo）。有它時先查**宣告**這張 issue 的已合併 PR，從 GitHub 讀每個 PR 的檔案清單；讀到的檔案數要等於 PR 自己的 `changed_files` 才算讀完。
- PR 的檔案與本機引用這個號碼的 commit 的檔案一起算，不是以 PR 取代本機：合併之後直接推到預設 branch 的 commit 也可能碰到 plugin，多讀只會多算。
- 結果是四種的封閉列舉：有宣告的 PR 而且檔案讀完；有宣告的 PR 但沒讀完（不收窄，並在 audit 寫明）；查完了沒有宣告的 PR（只讀本機，直接 commit 的路徑）；查不到（只讀本機，與 #816 之前相同）。
- PR 在哪個 repo 找：`origin` 就是 `R` 時在 `R` 找、引用寫 `#N`；`origin` 是 github.com 上的另一個 repo（獨立的程式 repo）時在那個 repo 找、只認 `R#N` 的完整寫法。查詢放在共用的 `scripts/lib/issueprs.py`。
- 本機 commit 的比對加上詞界：`#N` 前面不是 `[A-Za-z0-9_./-]`、後面不是數字，或前面是 `R`。這是 `references/pr-issue-matching.md` 的精篩，`idd-close` Step 4.5 與 `spec-change.py` 已經用在 commit 訊息上。
- audit 的 `Commits read` 與 `Plugins touched by …` 兩種 bullet 寫出讀了哪個來源；只讀本機時寫出原因。
- `idd-close` Step 6.5 把 `$GITHUB_REPO` 交給這支指令。

## Non-Goals

- 改 `idd-update` 與 `idd-close` Step 1.6 的 `--grep="#N"`（#348）。
- 不帶 `--github-repo` 時的行為：不問 GitHub，note 的文字與之前相同（只多了詞界）。
- 只提及這張 issue 的 PR：不讀它的檔案。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `distribution-detection`: host 的收窄先讀已合併 PR 的檔案，本機 commit 加上詞界，note 寫出來源。

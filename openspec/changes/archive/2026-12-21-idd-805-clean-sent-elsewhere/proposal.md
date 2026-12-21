**GitHub-side tracker**: #805

## Why

read guard 的 git clean 規則只看工作目錄。工作目錄不在含歸檔的 repo 附近時，`cd <repo> && git clean -fdx` 與 `git -C <repo> clean -fdx` 不會被擋，而 agent 的指令常以 `cd <repo> &&` 開頭。另外，`git stash --all`（`-a`）會收走被 ignore 的檔案，它對歸檔的影響沒有量過，只列在限制清單裡。

## What Changes

- 工作目錄不在歸檔附近時，指令同時含 git clean、帶 `x` 或 `X` 的旗標，以及一個會把指令送到別的目錄的字（換目錄的字、`-C`、`--git-dir`、`--work-tree`、`GIT_DIR=`、`GIT_WORK_TREE=`），hook 就拒絕。hook 不讀那個字指向哪裡，也不 stat：從任何工作目錄都拒絕，連沒有任何歸檔的 repo 也一樣。拒絕文字獨立，寫明出路是把那個 repo 當工作目錄、不帶這些字再跑（由原本的規則判定），不然請使用者自己跑。
- 用真的 git（2.55）量 `git stash --all`、`-a`：歸檔項目是 mode 0000，git 在移除任何檔案之前先讀每個被 ignore 的檔，讀不到就整個失敗，什麼都沒收走。所以不加規則，改寫進限制清單，連同條件：mode 不生效時（root、Windows、項目被改成可讀）歸檔會被搬進 stash。
- 限制清單 (a) 與 (c) 改寫；規格、hook 的 docstring、CHANGELOG 三處一致。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `correction-archive`

## Impact

- Affected specs: `correction-archive`
- Affected code:
  - Modified: `plugins/issue-driven-dev/hooks/archive-read-guard.py`, `plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`, `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`

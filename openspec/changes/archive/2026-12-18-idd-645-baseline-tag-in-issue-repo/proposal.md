**GitHub-side tracker**: #645

## Why

`idd-issue` 的 Step 3.6 在目前的目錄跑 `git tag` 與 `git push` 打 `idd-<N>-baseline`。`--target <owner/repo>` 讓 issue 所在的 repo 可以不是目前的 clone：tag 會落在目前的 repo（編號卻是別的 repo 的 issue），issue 真正所在的 repo 沒有 tag。目前的 repo 日後開到同一個編號時，這一步看到同名的 tag 就略過，那一張的 baseline 指向不相干的舊 commit。group 模式也一樣：`$NUMBER` 是 primary 的編號，但沒有任何地方把 `$GITHUB_REPO` 設成 primary 的 repo。

## What Changes

- 新增 `scripts/baseline-tag.py`。`place` 回答 tag 打在哪裡：目前的目錄在 git work tree 裡、而且 `origin` 的 URL 指向 issue 的 repo 時回 `cwd`，其餘一律回 `api`。`remote` 用 REST API 在 issue 的 repo 遠端預設 branch 目前指向的 commit 上建立 tag。
- Step 3.6 的區塊：`cwd` 時照原本的 git 流程，行為不變；`api` 時不在目前的目錄建 tag、不 push、不看目前 clone 的 tag，改呼叫 `remote`。`place` 沒有回答時不打 tag。
- API 失敗只印 `⚠ auto_tag baseline:` 警告，不中止；Step 5 的報告寫明沒有打 baseline tag 與原因。
- Step 3.G 在 primary 建成後把 `GITHUB_REPO` 設成 primary 的 repo，之後的步驟（3.5、3.6、4）都指向 primary。
- `references/config-protocol.md` 的 `auto_tag` 一節補上這條規則。

## Non-Goals

- `cwd` 那一種查預設 branch 仍用 `gh repo view`（GraphQL）。
- `idd-verify` 的 `idd-<N>-verified` tag。
- 清掉過去已經打錯 repo 的 tag。

## Capabilities

### New Capabilities

- `idd-issue-baseline-tag`: `idd-issue` 的 baseline tag 打在哪個 repo、怎麼打。

### Modified Capabilities

(none)

## Impact

- Affected specs: `idd-issue-baseline-tag`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/baseline-tag.py`
  - New: `plugins/issue-driven-dev/scripts/tests/baseline-tag-target/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/baseline-tag-remote-head/test.sh`、`scripts/tests/baseline-tag-guard/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`

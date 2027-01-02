## 1. 檢查

- [x] 1.1 Example「what the scan counts」逐列，以及沒有例外名單；驗證：suite `cross-block-vars` 的 A3 到 A4，寫程式前失敗
- [x] 1.2 [after: 1.1] requirement「The scan sees functions, arguments and unlabelled fences, and exempts no skill」：`scripts/lib/skillblocks.py`、`scan.py`、`limits.tsv`，十四個 Bash 跑不動的區塊改標 `text`；驗證：suite `cross-block-vars`

## 2. 值的檢查

- [x] 2.1 Example「what the helper answers」新增的列；驗證：suite `block-values`，寫程式前以結束碼 2 失敗
- [x] 2.2 [after: 2.1] requirement「A block checks the values it carries」：`block-values.py` 的六種新值與重複給值，`references/self-contained-blocks.md`；驗證：suite `block-values`

## 3. 安靜的閘門

- [x] 3.1 Example「the silent gates in a new shell」：每個區塊照字面與填入後各跑一次，bash 與 zsh；驗證：suite `self-contained-gates`，對照原本的 SKILL.md 失敗
- [x] 3.2 [after: 3.1] requirement「A gate that was silent on an empty value stops, and prints what the next block reads」：`idd-issue` 七個、`idd-verify` 三個、`idd-implement` 兩個、`idd-close` 兩個、`idd-update` 一個；驗證：suite `self-contained-gates`
- [x] 3.3 切出這些區塊的其他 suite 跟著改；驗證：suite `skill-abort-defined`、`bundle-epic-create`、`gh-egress-rollout`、`actionability-gate`、`third-party-target`、`spec-wrapper-renamed`、`spectra-install`
- [x] 3.4 `CHANGELOG.md`

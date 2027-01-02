## 1. 測試

- [ ] 1.1 Example「when the rounds go round in circles」新增的列（改名、搬到修正寫的行、不相關而同名、新檔裡是另一類）：`verify-round` suite；驗證：改動之前的程式在改名的那一列失敗
- [ ] 1.2 Example「what became of the file of the earlier rounds」：真的 git 紀錄與三份報告，經過 `check`；驗證：改動之前改寫與改名的兩列都回 `no loop seen`
- [ ] 1.3 Example「what the answer says about the rule」：`idd-all-phase4-count` suite；驗證：改動之前三項失敗

## 2. 實作

- [ ] 2.1 [after: 1.1, 1.2] requirement「A report shows where each round was held and whether the rounds go round」：`verifyhistory.py` 用「同一類而且接得上」取代路徑相同，原因列出經過的檔案；驗證：`verify-round` suite
- [ ] 2.2 [after: 1.3] requirement「Rounds that go round get one fix that writes the spec first」：`stopmode.py` 的原因；驗證：`idd-all-phase4-count` suite
- [ ] 2.3 requirement「Rounds that go round get one fix that writes the spec first」與「A report says how large the change has become」：`references/fix-rounds.md` 的繞圈第 1 步與〈修正時〉第 6 點；驗證：`verify-round` suite 檢查這兩段存在
- [ ] 2.4 [after: 2.3] `references/verify-round.md`、`skills/idd-verify/SKILL.md`、`skills/idd-all/SKILL.md` 改成同一個說法，並寫明類別怎麼命名；驗證：與 `fix-rounds.md` 對照過

## 3. 收尾

- [ ] 3.1 [after: 2.1, 2.2, 2.3] `CHANGELOG.md` 寫明；驗證：文字與程式一致

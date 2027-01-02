## 1. 問題清單

- [x] 1.1 requirement「A run prints its questions and goes on」「A run waits once, at the step that needs the answer」「Only a person's message answers a question」「The report and the pull request list every question」：`run-questions.py` 與 `lib/runquestions.py`；驗證：`run-questions` suite
- [x] 1.2 requirement「Question tools are refused during a run」：`hooks/run-question-guard.py`；驗證：`question-hook` suite

## 2. 沒有回答時不做的事

- [x] 2.1 [after: 1.1] requirement「An unreadable question list prevents the merge」：`close-stage.py init --questions` 與 `question_guard`；驗證：`close-stage` suite
- [x] 2.2 [after: 1.1] requirement「An approval in a run needs the consent in the question list」：`idd_cloud_released` 與三個放行的地方；驗證：`cloud-consent` suite
- [x] 2.3 雲端拒絕 `--no-pr`：`rest-queue.py args`；驗證：`cloud-session` suite

## 3. 釐清的列

- [x] 3.1 [after: 1.1] Scenario「A run asks and nobody answers」「A row nobody answered in a run」：`clarity-rows.py` 的 `defer` 與兩個 skill 的區塊；驗證：`clarity-rows` suite

## 4. Skill 與文件

- [x] 4.1 [after: 2.1, 3.1] 每個發問的 skill 改成登記、印出、往下走；文字裡的每個 `--site` 都在表上，表上的每一個都有人用；驗證：`run-questions` suite
- [x] 4.2 [after: 4.1] `idd-all` 兩條 path 同一套規則，移除 ralph-loop 的檢查；驗證：`cloud-session`、`rest-queue`、`plan-routing-consistency`、`idd-all-phase4-count` suite
- [x] 4.3 [after: 4.2] 說明文件與其他規格

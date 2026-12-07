## 1. Step 0.7 and the token table

- [x] 1.1 Test the rows of the Example "a session that was taken over writes nothing, whatever became of the run" that go on, against what the Example now states: `record`, `report`, `gate` and `run` exit 0 and do their work (`scripts/tests/rest-queue/test.sh`; the fake gh answers the query whether a report is hidden); each new check fails on a mutant of what it guards
- [x] 1.2 Remove the sentence that took a run for a rest run by the path of `CWD` from the requirement "idd-all runs rest mode as a loop over the single-issue pipeline"

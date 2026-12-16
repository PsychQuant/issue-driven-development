## 1. Findings of verify round 3

- [x] 1.1 Requirement "idd-all runs rest mode as a loop over the single-issue pipeline", Example "a run that names the issue settles an earlier run before it records its own": the changed rows (marker spec-example: idd-all-rest / a run that names the issue settles an earlier run before it records its own in plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh). Verified by the rest-queue suite.
- [x] 1.2 Requirement "One decision says who may write in the directory of an issue": a file in the place of the state folder. Verified by the rest-queue suite.
- [x] 1.3 Requirement "A rest run keeps its review flag": settle-merge with no token, an earlier one and the run's, when the lock cannot be opened. Verified by the rest-queue suite.
- [x] 1.4 Requirement "The Diagnosis says whether the premise of the issue still holds", Example "a rest run does not merge an issue whose premise is gone": the five rows (marker spec-example: idd-all-rest / a rest run does not merge an issue whose premise is gone in plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh). Verified by the close-stage suite.

## 1. Findings of verify round 4

- [x] 1.1 Requirement "The Diagnosis says whether the premise of the issue still holds", Example "a rest run does not merge an issue whose premise is gone": the row of a change during the wait for CI (marker spec-example: idd-all-rest / a rest run does not merge an issue whose premise is gone in plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh). Verified by the close-stage suite.
- [x] 1.2 Requirement "A rest run keeps its review flag": run keeps a result written while it read the pull request, and stops. Verified by the close-stage suite.

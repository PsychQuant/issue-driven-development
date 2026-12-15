## 1. recheck

- [ ] 1.1 Requirement "An issue is looked at again between its diagnosis and its implementation", Example "a question that came up in the diagnosis stops the issue before it is implemented": the five rows, and next after the record (marker spec-example: idd-all-rest / a question that came up in the diagnosis stops the issue before it is implemented in plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh). Verified by the rest-queue suite.
- [ ] 1.2 Requirement "The commands of one rest run do not overlap": recheck takes the token. Verified by the token table of the rest-queue suite.
- [ ] 1.3 The skill runs recheck between Phase 2 and Phase 3 of a rest issue. Verified by the rest-queue suite, which reads the command in step 4.

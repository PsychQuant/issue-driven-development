## MODIFIED Requirements

### Requirement: A meeting in a chain is an outcome of its own

After each `/idd-all #M --in-chain` whose issue is not at `verified`, the chain shell SHALL ask `scripts/run-route.sh` which route the run took. On `meeting` it SHALL record the issue as a meeting, SHALL NOT mark its root as failed, SHALL NOT remove an issue from the queue, and SHALL go on to read the issues the run spawned. Every other answer, `unknown` included, SHALL be handled as a failure as before, unless the requirement "A verify FAIL without a Blocking finding does not halt its root" applies.

The helper SHALL answer `code` when the checked-out branch has a commit of the issue that is not on the base (the commit that records the attachment manifest of a meeting does not count), `meeting` when there is none and the latest trusted Diagnosis records meeting, `other` when there is none and the Diagnosis records another type or is missing, and `unknown` when git or GitHub did not answer.

The final report SHALL list each meeting with the next step `/idd-all` gives: `/idd-plan`, or `/idd-close`. The cluster pull request SHALL NOT name a meeting in its `Refs` line: once merged, it would read as work that landed for that issue. When the cluster branch has no commit the chain shell SHALL NOT push it and SHALL NOT open a pull request.

#### Scenario: a meeting among the roots

- **WHEN** a chain over root #5, a meeting, and root #12 runs, and the run of #5 stops at diagnosed
- **THEN** #12 is processed, the report names #5 as a meeting that waits for a person, and the pull request names #12 only

##### Example: the route a run took

| commits of the issue on the branch | latest trusted Diagnosis | answer |
| --- | --- | --- |
| none (other commits name #55 or mention the issue) | meeting | `meeting` |
| none | bug | `other` |
| one with `(#7)` at the end of its subject | meeting | `code` |
| one with a line `Refs #8` | meeting | `code` |
| only the attachment manifest of a meeting | meeting | `meeting` |
| none | GitHub does not answer | `unknown` |

## MODIFIED Requirements

### Requirement: idd-all-chain handles a used-up Codex quota once for the whole chain

`idd-all-chain` SHALL accept `--accept-no-cross-model` and SHALL pass it to every sub-run. Before it makes the cluster branch it SHALL probe the cross-model seat once, and when the quota is used up and the flag was not given it SHALL ask whether to go on without the seat. A sub-run does not run the start-up probe of `idd-all` again; it is unattended, so the probe of each verify round does not stop it; an issue verified without the seat counts as verified, and the cluster pull request names those issues. A sub-run that ends with `Verify stopped:` all the same has no `verified` phase and is handled as a failed root, while the other roots go on.

#### Scenario: A chain on an account without quota

- **GIVEN** `idd-all-chain #5 #9` and a used-up quota
- **WHEN** the person answers that it should go on
- **THEN** every sub-run goes on without a second question, and the cluster pull request names the issues verified without the seat

##### Example: the flag of a chain reaches its sub-runs

| Call | Passed to each sub-run |
| --- | --- |
| `idd-all-chain #5 --accept-no-cross-model` | `--accept-no-cross-model` |
| `idd-all-chain #5` | nothing |

##### Example: a sub-run of a chain does not probe again

| Run | Start-up probe |
| --- | --- |
| `/idd-all #5` | yes |
| `/idd-all #5 --in-chain` | no |

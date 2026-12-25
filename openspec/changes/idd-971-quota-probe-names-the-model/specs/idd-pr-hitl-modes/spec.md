## ADDED Requirements

### Requirement: The start-up probe names the model of the cross-model seat

The probe that `close-stage.py init --codex-call` makes SHALL name the model that the cross-model seat is to run with, resolved for the directory given with `--cwd` by the function that `verify-round.py codex-profile` and `verify-round.py probe` use (`idd-verify`, requirement "Codex channel is fully dependency-resolved"). When no model can be resolved, `init` SHALL make the probe without one and SHALL write the run state all the same, and the line it prints SHALL say why there was no model. Without `--codex-call` nothing is resolved. The probe that `idd-all-chain` makes for its sub-runs SHALL be `verify-round.py probe`, which names the model in the same way.

#### Scenario: A codex-call without a model of its own

- **GIVEN** a `codex-call` that refuses a call without `--model` before it sends anything, and a quota that is used up
- **WHEN** a run starts
- **THEN** `init` names the model of codex-pro, says that the quota is used up, and writes `cross_model_quota` true into the run state

##### Example: what the start-up probe names

The quota is used up in every row.

| `codex-call` | codex-pro | Named | `cross_model_quota` | The line |
| --- | --- | --- | --- | --- |
| requires `--model` | installed | the model of `defaults.json` | true | the quota is used up |
| has a model of its own | installed | the model of `defaults.json` | true | the quota is used up |
| requires `--model` | not installed | none | false | no model could be resolved, and why; cannot tell |
| has a model of its own | not installed | none | true | no model could be resolved, and why; the quota is used up |
| requires `--model` | installed, with a profile in the project | the model of the profile | true | the quota is used up |
| requires `--model` | installed, and the profile of the project says `--output` | none | false | no model could be resolved, and why; cannot tell |

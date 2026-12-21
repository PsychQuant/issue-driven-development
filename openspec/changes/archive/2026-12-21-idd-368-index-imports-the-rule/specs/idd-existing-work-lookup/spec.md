## MODIFIED Requirements

### Requirement: One helper SHALL answer whether work already exists for an issue

A script `scripts/check-existing-work.sh <owner/repo> <issue-number>...` SHALL return, for every issue number given, a verdict and the list of evidence it found, as JSON on stdout. It SHALL fetch the open PRs, the merged PRs and the remote branches once for the whole call and match every issue on the client side. It SHALL be the only implementation of the question "does work already exist for issue N" (the evidence kinds and the verdict): no calling skill SHALL carry its own matcher for "which PR addresses issue N". The exit status SHALL be 0 whenever a result was produced, including a result whose verdict is `unknown`, 1 when no result could be produced at all, and 2 for a usage error.

The rule for whether a text references `#N` has two layers, mentioned and declared, and SHALL have one definition: the module `scripts/lib/issuerefs.py`. The helper SHALL import it and SHALL NOT define the pattern itself. Besides the helper, exactly one program imports the module directly, and this list SHALL NOT be extended by analogy: `scripts/pr-ref-index.py`, which sorts the open PRs of a whole `idd-list` listing into declared and mentioned (requirement "The idd-list index SHALL use the same matching rule"). It asks no question about existing work; for that, `idd-list` calls the helper like every other skill. When the module cannot be loaded the helper SHALL exit 1 with nothing on stdout and name the module on stderr, so that its callers read the result as `unknown`.

#### Scenario: Several issues in one call

- **WHEN** the helper is called with three issue numbers
- **THEN** the PR lists and the branch list SHALL be fetched once, not once per issue
- **AND** the JSON SHALL contain one entry per issue number

#### Scenario: A caller needs the matching rule

- **WHEN** a skill other than the helper needs to know whether work already exists for an issue
- **THEN** it SHALL call the helper and SHALL NOT embed its own pattern

#### Scenario: The idd-list index sorts the PRs of a listing

- **WHEN** `scripts/pr-ref-index.py` decides which open PR declares which listed issue
- **THEN** it SHALL import `scripts/lib/issuerefs.py` and SHALL NOT embed its own pattern

#### Scenario: The module is missing

- **WHEN** the helper runs and `scripts/lib/issuerefs.py` cannot be loaded
- **THEN** it SHALL exit 1, print nothing on stdout and name `issuerefs.py` on stderr

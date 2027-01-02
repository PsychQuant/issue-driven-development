## ADDED Requirements

### Requirement: The gate runs nothing without the module about submodules

`idd-ci-gate.sh` SHALL read which submodules a commit records, and which of them the user's repository holds, with `scripts/lib/submodules.py`, which `rest-queue.py` asks as well (capability `idd-all-rest`). It SHALL load the module by its file name beside the script, before it looks at the configuration. When it cannot, `run` and `status` SHALL exit 4 with `RESULT=error` and a message that names the file, whatever `ci` says and also in a repository without submodules, and SHALL run nothing: an installation that lacks the file is not complete (#984).

#### Scenario: the module about submodules is missing

- **WHEN** the gate is called, and `lib/submodules.py` is not beside the script
- **THEN** it exits 4, names the file and runs nothing

##### Example: the gate without lib/submodules.py

The repository has no submodule.

| `ci` | Call | with the file | without it |
| --- | --- | --- | --- |
| no configuration | `status` | exit 3 | exit 4 |
| `{"mode":"remote"}` | `status` or `run` | exit 10 | exit 4 |
| a command | `status` | exit 0 | exit 4 |
| a command | `run` | exit 0, and the command ran | exit 4, and it did not run |

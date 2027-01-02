## MODIFIED Requirements

### Requirement: A local build is made only from the sources of the named version

A plugin that was installed from a checkout has the sources of `main`, before the executable built from them is released, so an installed plugin can hold sources that are newer than its record. Before a local build the launcher SHALL take the SHA-256 over the package, without git and with the function the release program uses, and compare it with `source` in the record. When the two differ it SHALL NOT build, and SHALL exit 69 with a message that says so, names the network or `curl` when a released file could be had with it, and says that a later update of the plugin corrects it. It SHALL NOT tell the user to install the plugin again. It SHALL NOT take the SHA-256 when the executable is in the cache.

#### Scenario: The version was raised in the sources and is not released yet

- **GIVEN** a plugin whose Swift sources changed after its record was written
- **WHEN** the launcher runs
- **THEN** it uses the released file of the record, and never a build of the newer sources

##### Example: the sources and the record

| Sources | Released file for the platform | Server | Result |
| --- | --- | --- | --- |
| those of the record | none | not used | local build |
| newer | recorded | reached | the released file |
| newer | recorded | not reached | exit 69, the message names the network first |
| newer | none | not used | exit 69 |

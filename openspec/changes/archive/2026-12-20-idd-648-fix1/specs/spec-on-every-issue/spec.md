## MODIFIED Requirements

### Requirement: Spectra's skills are followed from their own text when the session lacks them

Where the contract or `idd-all` Phase 3b calls a Spectra skill (`spectra-discuss`, `spectra-propose`, `spectra-apply`, `spectra-verify`) and the session does not list it, the wrapper SHALL read the text that Spectra's command prints for it, `<command> instructions --skill <name>` with the name without the prefix `spectra-`, and SHALL follow that text with the same arguments. It SHALL NOT stop for a missing skill, and SHALL NOT replace the text with steps of its own. The Implementation Complete comment SHALL say which skills were followed this way and why.

`spectra-discuss`, which only `idd-all` Phase 3b uses, is the one that can be missing altogether: when the session does not list it and `instructions --skill discuss` prints nothing, `idd-all` SHALL skip the discuss step, SHALL hand the Strategy of the Diagnosis to propose as the conclusion, and SHALL say so in Implementation Complete. The preflight therefore does not ask for it.

The preflight SHALL run `<command> instructions --skill` for `propose`, `apply` and `verify`, in a repository where it has not answered otherwise before the check for the spec directory. When one of them exits with a code other than 0, prints nothing, or cannot be run, it SHALL answer `install-spectra` with an empty `install` and a message that begins with `update Spectra:` and names the command that printed nothing.

#### Scenario: a clone without the generated skill files

- **GIVEN** a repository whose generated Spectra skill files are not tracked, freshly cloned, and `spectra` on PATH
- **WHEN** an unattended run reaches the propose step
- **THEN** it follows the text of `spectra instructions --skill propose`, and the run goes on

##### Example: the preflight asks Spectra for the text of its skills

| `instructions --skill` | `status` | `install` | Exit |
| --- | --- | --- | --- |
| prints text for `propose`, `apply` and `verify` | `ready` | absent | 0 |
| `Unknown skill` and exit 1 | `install-spectra`, the message begins with `update Spectra:` | empty | 1 |
| exit 0 and no output | `install-spectra`, the same message | empty | 1 |
| prints for those three, fails for `discuss` | `ready`; the discuss step is skipped | absent | 0 |
| prints for `propose` and `apply`, fails for `verify` | `install-spectra`, the same message | empty | 1 |

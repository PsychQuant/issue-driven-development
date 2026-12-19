## MODIFIED Requirements

### Requirement: A capability left without a requirement is removed with the archive

When a change removes requirements from a capability and its main spec holds no requirement after the archive, `spec-change.py archive-settle` SHALL delete that main spec, SHALL delete its directory when nothing else is in it, and SHALL name the file in `removed`. When that leaves the spec directory's `specs/` empty, it SHALL write an empty `.gitkeep` there, as `spectra init` does, so that git keeps the directory and the link check does not read it as missing. The deletion SHALL go into the archive commit; the text stays in the history and in the archived delta. A capability from which the change removed nothing, and one that still holds a requirement, SHALL NOT be touched.

#### Scenario: every requirement of a capability is removed

- **GIVEN** a change whose delta removes the nine requirements that a capability holds
- **WHEN** the close-out runs
- **THEN** the capability's directory under the spec directory's `specs/` is gone in the archive commit

##### Example: a capability without a requirement after the archive

| delta | main spec after the archive | directory holds | after `archive-settle` |
| --- | --- | --- | --- |
| removes the only requirement | Purpose and an empty Requirements section | only `spec.md` | the directory is gone, `removed` names the file |
| the same, and it is the only capability | the same | only `spec.md` | the directory is gone, and after the commit `links` prints `ok` |
| the same | the same | `spec.md` and `notes.txt` | `spec.md` is gone, `notes.txt` stays |
| removes one of two | one requirement | only `spec.md` | the file stays, `removed` is empty |

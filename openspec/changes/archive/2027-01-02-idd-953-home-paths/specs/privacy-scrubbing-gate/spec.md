## MODIFIED Requirements

### Requirement: The wrapper's mechanical net SHALL be a closed list of mechanical items

As a last-resort safety net, the wrapper SHALL refuse a small closed list of items that are matched by shape, and nothing is added to it by likeness: (1) an absolute home path of the form `/Users/<name>`; (2) a project path copied out of the user's `~/.claude.json` (the bare file name is public and is not matched); (3) an `@login` mention that was not attested; (4) a reply whose points come from pasted third-party text, attested at `light`; (5) an email address, a `Message-ID:` header, or a home path of Linux or Windows, as the capability `gh-egress-identifier-net` says. Items 1 to 3 SHALL be checked at every level. The net SHALL be a backstop, NOT the detection mechanism, and a further item SHALL need a change of its own.

#### Scenario: literal home path caught even if LLM misses it

- **WHEN** a drafted body contains `/Users/<name>` with an account name in place of `<name>`, and the LLM self-review did not flag it
- **THEN** the wrapper refuses the dispatch, at every level

#### Scenario: an ordinary body is not caught

- **WHEN** a body holds an unpublished code name, or the bare file name `.claude.json`
- **THEN** the wrapper lets it through: the self-review is what finds a code name

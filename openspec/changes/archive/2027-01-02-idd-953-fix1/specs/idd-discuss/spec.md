## MODIFIED Requirements

### Requirement: Authorised egress through existing gate
Only an explicit publish operation SHALL permit mutations. Each mutation SHALL pass the existing privacy and mention checks using its complete body and title. Disabled, locked, closed, or unwritable destinations and incomplete deduplication reads SHALL stop writes.

#### Scenario: Local path inside a supplied transcript
- **WHEN** the payload includes a literal macOS home path
- **THEN** the existing egress gate refuses publication before a GraphQL mutation

##### Example: a payload with a macOS home path

- **GIVEN** a payload whose summary, or whose title, holds `/Users/<name>/work` with an account name in place of `<name>`, attested at `warn`
- **WHEN** it is published
- **THEN** the gate refuses it and nothing is written

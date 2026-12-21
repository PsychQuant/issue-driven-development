## MODIFIED Requirements

### Requirement: The carve-out branch of Stage 4.5 writes through no symlink

Before the add-exception branch of `idd-issue` Stage 4.5 writes anything, it SHALL check whether `.gitignore` is a symlink. When it is, the branch SHALL write nothing, SHALL say why in one line on stderr, and SHALL fall back to `skip-commit`, as it does when `git-ignore-block.sh` refuses. A rewrite of `.gitignore` in the branch SHALL go through a new scratch file made by `mktemp` beside it, never a fixed name, that is renamed over `.gitignore` only when it is complete, and SHALL keep the mode of `.gitignore`. When a rewrite fails, `.gitignore` SHALL keep its whole text, the scratch file SHALL be removed, and the branch SHALL say so and fall back to `skip-commit`; when the rewrite before the helper failed, the helper SHALL NOT run.

#### Scenario: A dangling symlink

- **GIVEN** a `.gitignore` that is a symlink to `.git/hooks/post-checkout`, which does not exist
- **WHEN** the branch runs
- **THEN** the hook is not created and the decision is `skip-commit`

##### Example: the writes of the Stage 4.5 branch itself

| Work tree, in bash and in `zsh -f` | Result |
| --- | --- |
| `.gitignore` is a dangling symlink to a hook | skip-commit; the hook is not created; the link is unchanged; one line on stderr |
| `.gitignore.tmp` is a symlink to a hook, `.gitignore` has a bare `.claude/` | the carve-out is written; the hook is unchanged; `.gitignore` is a regular file with the mode it had |
| the same, with a block of the format before #192 | the same |

##### Example: a rewrite of .gitignore that fails

| Rewrite that fails, in bash and in `zsh -f` | Decision | `.gitignore` |
| --- | --- | --- |
| the removal of a block of the format before #192 | `skip-commit` | unchanged |
| the removal of the bare `.claude/` line | `skip-commit` | whole, with the carve-out |

## ADDED Requirements

### Requirement: The carve-out branch of Stage 4.5 writes through no symlink

Before the add-exception branch of `idd-issue` Stage 4.5 writes anything, it SHALL check whether `.gitignore` is a symlink. When it is, the branch SHALL write nothing, SHALL say why in one line on stderr, and SHALL fall back to `skip-commit`, as it does when `git-ignore-block.sh` refuses. A rewrite of `.gitignore` in the branch SHALL go through a scratch file made by `mktemp` outside the work tree, never a fixed name beside `.gitignore`, and SHALL keep the mode of `.gitignore`.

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

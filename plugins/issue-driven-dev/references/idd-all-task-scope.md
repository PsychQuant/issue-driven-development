# IDD task scope

`chain` and `node` are independent of the agent count, interaction and
execution environment. The root set and the scope are separate inputs.

| Invocation | Scope |
| --- | --- |
| `/idd-all #42` | chain by default, unless target config selects node |
| `/idd-all #42 #43` | legacy separate per-issue batch unless target config explicitly selects chain |
| `/idd-all chain #42 #43 --bfs` | named multi-root cluster with eligible emergent descendants |
| `/idd-all #42 #43 --one-pr` | fixed named group, first issue leads, only when the canonical handler supports it (#970); never admits emergent descendants |
| `/idd-all node #42` | only #42, file follow-ups |
| `/idd-all #42 --scope node --no-pr` | node and existing direct-commit path |
| `/idd-all "describe the new issue"` | create once, read back root, chain |
| `/idd-all rest` | backlog queue, existing per-node workflow |

The setting is `"task_scope": "node"` or `"task_scope": "chain"` in the
target clone's IDD config. An explicit selector overrides configuration; a
typo, unknown mode, duplicate selector or unsupported combination stops.
Chain is PR-only; a repository configured `pr_policy: never` or `ask`
needs explicit `--pr` to choose it. No argument still means rest, not a
request to create an issue named chain or node. An internal child always
runs node; don't pass the public scope selector on it.

`--one-pr` is an explicit fixed-group request, not a chain alias. It selects
the existing node-side group handler even when configuration defaults to
chain. The argument order and flag are preserved. Explicit chain or BFS
with `--one-pr` is refused before mutation; if the canonical parser does not
yet support `--one-pr`, the router repeats that refusal. Any new canonical
flag not known to the chain executor is rejected rather than silently
dropped. The legacy bare list is not implicitly widened to a cluster.

The native local entry reuses the internal cluster engine in a separate
standalone clone, with clear existing-work checks before root and child
dispatch. It does not switch the user's main. The total cap of ten counts
all admitted root/child identities, including a purged one, with depth
three. Upstream tracking is filed only even if marked same-file.
Use node explicitly in native Claude cloud until a real portable chain
executor is present. Chain/rest and local stop modes that the existing
chain runner cannot support are refused instead of dropping flags.

This is the review-only migration slice of #457, not #393's automatic
aggregate close-stage implementation. A child report, missing review
seat or old issue status is not proof of the final cluster head. The
old visible entry removal is coordinated with #930, and native full
workflow verification is not certified by isolated argument/queue tests.

## Implemented in this slice

- [x] Deterministic scope router with chain default, explicit node and config.
- [x] Refuse incompatible/unknown arguments before side effects; do not recurse
      on internal chain calls or silently downgrade unsupported chain.
- [x] Wire the canonical entry into original root/new-issue flow and reuse the
      local chain engine via a separate clone and review-only handoff.
- [x] Bound tracker/spawn admission, reject duplicate, wrong-root, malformed
      and upstream tracking entries, retain blocked findings.
- [x] Offline argument, cap, dedup, native scope guard fixtures.
- [x] Preserve fixed-group flags when #970's canonical parser is present;
      refuse conflicting scope and unknown future chain options; retain
      unconfigured multi-ID legacy batch.

- [x] Exact unverified cluster-range handoff captures all admitted phases and
      partial failed descendants' commit references; pin the pushed SHA and
      require exact remote readback before PR creation. Legacy chain cannot
      imply aggregate PASS from per-node phases.

- [x] Consume the observed chain handoff in canonical PR verification: full
      code-member scope, pinned Git diff, fresh PR body/base/head checks,
      rendered per-member coverage and independent review gate. Hold known
      incomplete candidates instead of posting aggregate PASS. Offline
      fixtures only, no claims of live review or automatic close.

- [x] Bind every observed member's repo/issue numeric identity, current state,
      update revision and title/body digest to the canonical requirements input;
      materialize exactly from checked observations and check the sealed inputs
      before dispatch, aggregate and publication. Attachment/comment-only input
      freshness remains pending.

## Required before completing #457

- [ ] Native execution acceptance: actual clean named/new root, existing work,
      interrupted creation and locked clone tests; attended/unattended policy
      propagation, full authoritative member evidence.
- [ ] Integrate aggregate verified head, all-member guardrails and exact
      cluster close-stage decided in #393, coordinate with #970; no auto-merge
      until implemented and independently reviewed.
- [ ] Native chain-from-rest and durable cross-host executor acceptance
      (#988); maintain distinct backlog selection and scope.
- [ ] Reconcile #930 menu/references and remove the old public chain name;
      maintainer controls breaking release/version. Spectra validate/archive
      and native multi-seat review remain pending.

## 1. Shared contract

- [x] Add deterministic online profile/mode planning, approval-bound new-issue intake routing and exact-head draft handoff helper.
- [x] Add offline fixtures for missing capabilities, single/multi, unknown inputs, stale receipts, new issue dedup and test/review routing.
- [x] Resolve chain/node independently, require a proven chain executor, bind exact cluster membership in handoff.
- [x] Durable local one-shot intake claim + fake concurrent/lost-response/restart fixtures; no cross-host claim or actual remote write.
- [x] Native user-authenticated REST lookup: all states, exact writer/repo IDs, direct issue readback and payload digest; fake REST and durable-journal integration fixtures.
- [x] Persist native numeric repository/writer/issue identity with the original digest; refuse identity substitution, downgrade, and unreconciled older journal schema.
- [x] Native fixed-writer dispatcher connects actual canonical egress to durable reservation, preserves a verified positive creation receipt and requires fresh exact readback before resume (fake REST fixtures).
- [x] Native canonical egress accepts explicit draft creation; validates receipt and does not blindly retry unknown outcomes (offline fixture).
- [x] Fixed-local root/child execution and one-shot draft reservation with pinned journal, candidate and receipt; offline two-selector race, isolated local Git branch/main WIP, and lost-report/mismatch fixtures. No Workboard lease replacement.
- [x] Canonical opt-in same-repo pinned draft POST receipt with before/after authority/ref checks and exact positive response (fake REST); no replay or legacy-mode regression.
- [x] Native fixed-local draft readback from exact pinned GitHub.com repository, writer, head/base refs, members and canonical PR declarations into the existing execution journal (fake REST); unknown remains held, no POST.
- [x] Bind fixed-local draft approval to exact candidate, numeric writer and byte-exact title/body digest before reservation; reject modified content or writer in native readback and hold older unbound execution journals. No new host publishing path.
- [x] Native fixed-local draft publication adapter: actual durable prepare winner, canonical exact gated POST, positive identity pin, independent readback, and no-replay fake REST tests; trusted host authorization remains external.
- [x] Native fixed-local pre-checkout admission adapter: fresh pinned identity and canonical existing-work observation, single journal winner, post-claim recheck, and fake REST/real isolated Git race tests. Host selector/dispatch wiring remains pending.
- [x] Fixed-local native child admission using trusted canonical spawn event, durable parent/depth/readiness, fresh canonical existing-work checks and reciprocal root/child ownership, with blocked members retained. Full chain executor, host authorization and exact-head aggregate review remain pending.
- [x] Document the portable entry and canonical gate/transport boundaries, leaving native default unchanged.

## 2. Host integrations (remaining)

- [ ] Wire both native direct-continuation and patrol/named selectors into the same real execution authority before checkout; a board-backed host uses existing #909/#910 claim/collector, not a competing local ledger. Verify actual gated draft dispatch and quiescence/reconciliation; do not enable a second authority.
- [ ] Implement the actual portable chain executor with canonical bounded spawn admission, dedup and durable cluster journal; preserve the native #457 integration boundary.
- [ ] Map real Codex and Dot host dispatch, shell/test, spec, user confirmation and durable-state operations.
- [ ] Implement and verify equivalent exact-payload egress and publication adapters, including durable reservation, creation/readback/resume and draft creation, in hosts without native authenticated gh; verify native adapter using actual approved host confirmation and semantics.
- [ ] Exercise one disposable issue/PR fixture through the whole canonical workflow and real CI with each available host; report unavailable hosts as blocked and preserve native rest/chain safeguards.
- [ ] Verify handoff of a real single-agent draft to independent review of the exact head; canonical verification and Spectra archive.

The offline contract, fixed GitHub.com writer integration and fixed-local execution reservation primitive and native pre-checkout adapter are implemented. Live host approval, additional canonical issue semantics, non-native adapters and full native acceptance are not certified by the fixtures.

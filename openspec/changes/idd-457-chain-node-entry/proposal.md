# Default chain and explicit node scope (#457)

Refs #457, #988. The existing #930 addresses human-visible menu entries;
this change tackles the second part without duplicating it. A scope route
before any write selects chain (default for a named root/new description) or
node. The current internal chain engine stays behind the canonical entry
during this migration; no second public pipeline. Rest is separate backlog
selection. Use trusted config, no inferred approvals, and keep the user's
checkout unchanged.

The native cluster dispatcher remains review-only until the aggregate
close-stage work decided in #393/#457 is validated. This avoids inferring
aggregate verification from per-node status or weakening merge safeguards.
The native cloud chain, chain within rest, and portable live host adapters
are not implemented by this slice.

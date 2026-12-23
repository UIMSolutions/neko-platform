# Reservation migration approval eligibility

The read-only migration pilot now has three separate gates: legacy and
inventory reconciliation, manifest integrity, and approval eligibility.
The latter checks an independently retained approval against current
trusted observations and the exact submitted manifest/payload. It is not
a grant, signature, authorization service, or cutover operation.

## Required trusted inputs

- Current resolved domain, tenant, account, plan, legacy keys and source,
  mapping and inventory revisions.
- Latest approval record, record revision, state and independently retained
  manifest fingerprint, loaded from an access-controlled approval repository.
- Current policy revision and separate approve/execute decisions for the
  canonical approver and authenticated, designated executor, scoped to the
  exact migration. Use stable principal identities, not display names or aliases.
- Trusted clock and configured maximum approval lifetime in seconds. The
  expiration endpoint is exclusive; no default lifetime is implied.

Adapters must obtain these observations independently. Do not populate them
from the request, manifest or unauthenticated claims. A boolean in this
internal projection is not itself proof of a permission. Require distinct
approver and executor principals (proposed four-eyes pilot policy). An
unknown, revoked or consumed approval, stale record/policy/revision,
unassigned scope, invalid time window, mismatch or denied authority fails
closed. Diagnostic codes contain no identifiers or locators.

## Cutover boundary (not implemented)

Eligibility can become stale immediately after evaluation. Before any
write, obtain a source fence (including provider and mapping consistency),
recheck current authoritative evidence and permissions, and prevent approval
replay and target overwrite. Approval consumption and target initialization
must be one durable atomic transaction or an explicitly designed durable
protocol with crash/retry recovery; independent CAS operations on separate
keys cannot be assumed atomic. No fallback to a blind write or automatic
rebase. Test revocation races, concurrent execution, lost responses and
pre/post-commit interruption before production integration.

The current module neither reads actual approval state nor consumes approvals.
It calls no provider, writes no data, and exposes no endpoint. It must not be
used directly as an authorization boundary. Deployment-specific authority
adapters, identity normalization, evidence provenance and a reviewed replay
and revocation protocol remain open. No production readiness or accreditation
is asserted.

# Legacy reservation inventory reconciliation (stage 3)

Follow-up to #15 and #24. The new read-only application service compares
a valid typed candidate with an independently collected inventory evidence
projection for one resolved security-domain/tenant/account/plan scope.

## Evidence boundary

An authoritative internal collector must capture the complete control-plane
inventory and reconcile the provider observations before constructing evidence.
It must include unfinished and failed operations, cleanup-pending instances
and bindings, tombstones, and resources not yet represented in the candidate.
Do not create evidence by projecting the candidate. A provider catalogue
or list of currently running instances alone is insufficient.

The caller supplies separately resolved source and inventory revision tokens.
The evidence must match both tokens and the trusted scope, and assert
completeness. Tokens are opaque and exact-match only. Neither this assertion
nor a successful comparison authenticates the collector, verifies freshness
at commit time, or grants authorization. A trusted collector and consistent
source snapshot/lease must be established separately.

## Checks

- Apply the existing Domains snapshot and binding validators first.
- Enforce one-to-one instance and binding evidence IDs; detect missing,
  surplus, duplicate, foreign-scoped and mismatched records.
- Compare subaccount, environment/consumer, lifecycle state, reservation
  units, and opaque provider-resource/binding reference exactly.
- Preserve evidence of in-flight operations; never infer that absent provider
  resources release quota.
- Never put identifiers, provider references or credential locators in the
  returned inventory diagnostic. No raw credentials are requested or stored.

The comparison is order-independent and requires no new DUB dependencies.
Unit tests cover stale and incomplete evidence, missing/surplus/duplicate
instances and bindings, scope mismatches, and differing quota/provider data.
A complete empty list is not proof of an empty provider: it still depends on
the collector and independently verified revisions.

## Remaining activation gates

Before an actual import, combine the structural/legacy comparison and this
inventory comparison, authenticate the evidence and mappings, reconcile
credential ownership and metadata, authorize the actor and scope, and bind
an approved migration manifest to the exact source/inventory revision and
candidate payload. Revalidate under appropriate source quiescence. Use CAS
for idempotent initialization only; never overwrite existing reservations.
Interrupted writes and provider orchestration still need separate tests.
This PR does not call any providers, mutate existing data, create migration
snapshots, or expose a production API.

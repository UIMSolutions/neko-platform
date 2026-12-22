# Legacy reservation migration preflight (stage 1)

Follow-up to #15 and #22. This is a conservative, read-only application
service, not an import or a production API. It uses the existing Landscape,
typed reservation scope, and Domains quota amount conversion. No data is
persisted or provider called.

## Required inputs

The internal caller supplies the complete legacy landscape for the selected
physical global account, its authoritative account key, a selected legacy
plan key, the resolved Domains account/tenant/plan/security scope, and one
explicit local (subaccount key, tenant key) to target (tenant, subaccount)
mapping for every subaccount holding that plan. Mapping provenance and
authorization are outside this first function. Do not construct it from
request headers or use display names as identities.

A positive report means only that these structural checks did not find a
blocker. It does NOT approve migration, establish mapping authenticity,
confirm equivalent units, or prove that any provider inventory is complete.
A single target tenant and security domain are supported per run; each
participating legacy subaccount must have exactly one local tenant. Repeated
local keys in different subaccounts are distinct tuples, not implicit aliases.
Mappings to duplicate target subaccount IDs, missing or surplus mappings, and
different target tenants are rejected.

## Blocking conditions

- Unresolved scope, missing/duplicate selected plan, or metered/unspecified
  billing unit. Even a fixed-fee plan requires separate confirmation of
  reservation-unit equivalence before import.
- Duplicate or empty directory/subaccount keys; missing/cyclic/excessive
  ancestor chain for a participating grant.
- Delegation through directories that do not manage entitlements, or grants
  on such directories. Do not flatten the hierarchy or invent grants.
- Missing, duplicated, nonpositive or unrepresentable finite quotas;
  unlimited under a finite parent; summed child allocations above capacity.
  The existing conversion function handles the legacy unlimited sentinel.
- Multiple tenants in one participating subaccount or multiple security
  domains sharing the plan. No automatic quota partitioning.
- Missing, ambiguous, foreign or colliding local-to-target identity mapping.

Diagnostics contain stable codes and internal legacy node keys, in traversal
order. Keep them within the authorized security domain. There is no public
endpoint and no automatic repair.

## Remaining gates

Resolve directory and entitlement IDs from authoritative mappings and
reconcile provider instances, bindings, and quota usage before building a
complete typed snapshot. Confirm metering and unit semantics independently.
Apply the existing Domains snapshot validators to the resulting candidate.
Require authorization, explicit migration approval, idempotency, durable CAS,
interruption-in-write fault tests, and provider orchestration before enabling
writes. Existing catalogue, role, provisioning and persistence paths are
unchanged. No migration of live data or distributed-storage claim.

The D unit test exercises a valid fixed-fee fixture, separate local default
tenants, mapping collisions, foreign tenant and domain, multiple local
tenants, over-assignment, overflow, unlimited under finite parent, missing
direct parent grant, ignored delegation, cycles, and metered-plan rejection.

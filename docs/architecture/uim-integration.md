# UIM integration baseline

Status: dependency alignment merged in #14; the Domains provisioning pilot is a candidate.

## Observed baseline

The previous tested main used Git revisions `d7c273ca8a88388d20f68ac801f1a4589ed067bb`
(Framework) and `120210eac4acaf162152d300e982592b88e109b3` (Foundation).
Neko already has a Foundation-backed compatibility adapter for text identifiers.
The candidate aligns with the released pair used by uim-domains:

- uim-foundation 0.2.0 (exact version)
- uim-framework 26.12.3 (exact version; itself requires Foundation 0.2.0)
- vibe.d 0.10.7 remains the locked baseline

The shared transitive versions are aligned with the successfully tested Domains
lock; unrelated Neko lock entries are preserved. The pilot adds only the Domains management subpackage at the tested commit `53b001af49aa73cf5d3206c285c47937ad03ee05`. Existing runtime endpoints and persistence are unchanged.

## Dependency direction
Neko -> UIM Framework -> UIM Foundation. The planned integration adds a selected UIM Domains subpackage at the application boundary.
Neko may directly use stable Foundation primitives where necessary. Foundation must not depend on Neko, Framework or vibe.d. Keep domain policy, account semantics, authorization and classification in Neko. Keep application ports and composition root; use adapters instead of leaking framework types into domain contracts.

## Migration gates
1. Establish green locked builds and tests for open, restricted, confidential and secret with LDC. Update dependency locks only in deliberate upgrade PRs.
2. Inventory actual UIM symbol usage including transitive imports; replace umbrella reexports with explicit imports and verify all configurations before narrowing DUB dependencies to subpackages. Check compatibility against the locked release, not only Framework main.
3. Establish a versioned Foundation release and test its core independently. Pilot a non-security-critical utility using a pinned release; avoid copying modules or depending on moving branches.
4. Evaluate generic repository, serialization, configuration and error adapters one at a time; retain persistence compatibility and test old records.
5. Verify deployment with no internet access and standalone operation; mirror pinned dependencies and artifacts as needed.

## Review risks
- A compile-time security-domain label is not proof of isolation. Verify separate deployment identities, storage, network and authorization boundaries.
- SHA-256 alone is not sender authentication. Do not claim accredited cross-domain transfer from hashing alone.
- Review trust of account-selection headers and host routing, public file exposure, separate REST and web authorization, and defaults for users without groups.
- Document and test actual recovery behavior separately from recovery plan metadata.
- JSON document read-modify-write needs concurrency and durability tests before replacing persistence adapters.

No claim of production readiness or security accreditation is made by this baseline.

## Service provisioning integration: adapter pilot

The application module `domainsprovisioning` calls the actual UIM Domains
service-instance quota validator, then checks the proposed creating instance,
active scope and provisionable plan. It uses explicitly resolved typed IDs.
The legacy quota amount adapter maps -1 to the unlimited flag, rejects
nonpositive finite values and int overflow, and does not change usage.
No implicit mapping of the local default tenant or transparent directory
hierarchies is introduced. Issue #15 tracks the authoritative mapping,
snapshot persistence and migration work.

All six workflows on the exact candidate and preceding main must pass before
merging. The external package resolution and lockfile gate are mandatory.

Keep the existing Neko catalogue, service assignments and rights intact:
catalogue permissions are not provisioned service instances, and the legacy
Landscape entitlement is not an authoritative hierarchical quota reservation.
Map a trusted global account, tenant, subaccount and plan explicitly at the
application boundary; never derive trust from arbitrary request fields or
collapse tenant identity into an account key.

UIM Domains owns the instance/binding lifecycles and quota snapshot checks.
Neko owns authorization, security-domain isolation, provider/secret adapters
and atomic persistence of the complete authorized reservation snapshot.
Complete the integration with explicit migration and concurrency tests before
exposing provisioning endpoints. No runtime provisioning is enabled by this PR.

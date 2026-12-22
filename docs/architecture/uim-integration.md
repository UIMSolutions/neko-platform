# UIM integration baseline

Status: incremental migration. The exact-release dependency alignment is a candidate until all six workflows pass.

## Observed baseline

The previous tested main used Git revisions `d7c273ca8a88388d20f68ac801f1a4589ed067bb`
(Framework) and `120210eac4acaf162152d300e982592b88e109b3` (Foundation).
Neko already has a Foundation-backed compatibility adapter for text identifiers.
The candidate aligns with the released pair used by uim-domains:

- uim-foundation 0.2.0 (exact version)
- uim-framework 26.12.3 (exact version; itself requires Foundation 0.2.0)
- vibe.d 0.10.7 remains the locked baseline

The shared transitive versions are aligned with the successfully tested Domains
lock; unrelated Neko lock entries are preserved. No new runtime dependency on
uim-domains is introduced in this dependency-only change.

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

## Service provisioning integration: next gate

After this candidate passes all six workflows (including immutable dependency
resolution and both DMD/LDC builds), revalidate main. Then pin a tested
uim-domains management package containing the service-instance quota validator.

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

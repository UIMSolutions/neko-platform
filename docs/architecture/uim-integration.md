# UIM integration baseline

Status: proposed, incremental migration.

## Observed baseline
Neko declares uim-framework ~>26.11.3 and locks 26.11.3; its umbrella module publicly imports uim.oop and uim.service. Infrastructure also imports uim.jsons and uim.service. Foundation currently documents an initial version descriptor and no published stable DUB release. Do not introduce a mandatory unresolved Foundation dependency.

## Dependency direction
Neko -> selected UIM Framework subpackages -> UIM Foundation (once migrated).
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

## Subpackage pilot
The next change replaces the aggregate dependency with oop, service and jsons at the existing version constraint. At tag v26.11.3, service depends on errors, core and oop; errors depends on jsons and oop; oop depends on core. Keep the existing public umbrella imports until a complete symbol audit and successful compilation demonstrate that removing them is safe. The lockfile version remains unchanged; validate actual DUB resolution and all domain builds in CI before merging. Foundation remains deferred until a compatible versioned release exists.

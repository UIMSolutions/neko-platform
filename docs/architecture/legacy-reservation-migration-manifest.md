# Versioned reservation migration manifest

The read-only migration pilot now prepares an exact candidate payload only after
both legacy hierarchy/quota reconciliation and independent inventory reconciliation
succeed. It reuses the typed Domains snapshot schema and does not create IDs,
write to the reservation store, call providers or enable production routing.

## Manifest v1

The internal manifest contains the resolved security domain, tenant, account and
service-plan scope, legacy account and plan keys, opaque source, mapping and
inventory revision tokens, snapshot codec schema, and SHA-256 of the precise
encoded payload. The manifest fingerprint hashes these fields in the documented
order with byte-length prefixes. Hashes use lower-case hexadecimal SHA-256.
Changes to payload bytes, revision tokens, schema or scope change the fingerprint.
This is a byte-level contract, not semantic equality of reordered entity arrays.

The caller supplies expected context independently of the candidate. A mapping
revision identifies an externally reviewed mapping; the code does not establish
that this revision actually names the provided mapping. Evidence completeness
and unit confirmation likewise remain external assertions. Inputs must be frozen
and collected consistently. Do not populate evidence by projecting the candidate.

## Verification

Retain the expected fingerprint in trusted, access-controlled state independently
of the submitted manifest. Verification requires that fingerprint, expected
context, supported schemas, matching payload and manifest hashes, valid decoded
snapshot and exact scope. A checksum supplied with its own payload proves
neither origin nor authorization. The current module has no persistence or
transport contract for the manifest and no signing/approval mechanism.

The payload includes internal provider and credential locators. Do not publish,
log or expose the payload, manifest scope identifiers or fingerprints publicly.
Keep all evidence within its authorized security domain.

## Remaining migration gates

- Authoritative source and inventory collection, provenance, credential ownership
  and reviewed mapping/version resolution.
- Trusted approval and fingerprint retention; recheck all source revisions and
  source quiescence immediately before cutover.
- Explicit authorization, empty-target CAS, idempotency, interruption recovery and
  reconciliation of partially completed external operations before any write.
- No production wiring until these gates and end-to-end migration tests pass.

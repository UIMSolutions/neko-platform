# Internal reservation snapshot codec v1

The versioned JSON array schema has explicit field order for the pinned Domains
types, a field-count build gate, canonical decimal strings, enum names, explicit
unassigned IDs, exact UTC audit instants (100ns ticks), and sorted map entries.
Unknown schema versions, wrong record lengths or types, invalid enum values,
noncanonical integers, duplicate map keys and invalid decoded snapshots fail
closed. Strings are preserved without interpreting identifiers as numbers.
The 16 MiB limit is a conservative pilot limit. Timezone presentation is
normalized to UTC; null versus empty maps/arrays are treated as equivalent.

Credential locators and other internal metadata are retained, not public
projections. Never place raw secrets in the snapshot; input sanitation and
deployment authorization remain external responsibilities. The local adapter's
service-owned filesystem and access controls are prerequisites, not encryption.

Tests cover round-trip with a new codec object, rejection of malformed schemas,
and the actual reservation transaction through memory and Linux file CAS
(reopened store, same process). The LDC CI additionally runs separate D
processes through the typed codec, file CAS and actual reservation transaction.
It checks a same-revision race, quota rejection after retry, and fresh readers
after forced process termination before commit and after acknowledged commit.
This does not inject a crash mid-write or simulate system power loss. Those
remain separate gates, together with baseline migration, authorization and
provider orchestration. No production wiring is introduced.

Updating Domains entities requires reviewing the field schema and migration
rather than changing v1 field order. Application logic additionally updates the
derived quotaRemaining together with quotaUsed in the same commit.

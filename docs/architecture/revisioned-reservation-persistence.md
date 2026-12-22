# Revisioned reservation persistence: storage contract pilot

The existing IDocumentStore exposes separate load/store operations. JSON file
replacement by rename does not prevent lost concurrent read/modify/write
updates; the existing landscape spans several collections. Do not use that
sequence to implement quota reservations.

The new IRevisionedDocumentStore is a separate, low-level compare-and-swap
contract. A single immutable payload contains one complete reservation
snapshot, including its scope, account/plan hierarchy, grants, instances and
bindings as appropriate. Revision 0 is absent, a successful creation yields
revision 1, each successful update advances exactly one revision, stale
writes fail without changing data, and revision overflow is rejected.
Deletion/reset is deliberately absent (avoids stale-revision reuse).

MemoryRevisionedDocumentStore is a **volatile reference for the contract**.
Its monitor protects read and compare/replace within the same instance;
the deterministic tests check competing stale reads, unchanged snapshots,
scope-key separation, and revision exhaustion. No crash durability, multi-process
coordination, or actual simultaneous-thread test is claimed.
No existing storage interface, repository or application wiring is changed.

## Production integration gates

- After PR #16, implement a typed reservation snapshot adapter based on the
  actual UIM Domains contract; derive unambiguous storage keys server-side
  from trusted tenant/account/plan IDs and deployment security domain.
- Validate the *complete* candidate and use CAS to persist reservation and
  instance/binding state together. Reject stale revisions and re-read/revalidate;
  never retry a stale snapshot blindly. No provider operation before successful
  reservation commit.
- Add a durable backend with real transactions/CAS across all participating
  processes, crash recovery, sanitized internal credential references, and
  explicit tests with multiple workers and process restart. A file rename alone
  or a process-local monitor is not sufficient.
- Keep existing Landscape and document collections unchanged until an approved
  migration reconciles hierarchical grants, metering and local scope mapping.
  No production routes are enabled. Issue #15 tracks the integration.

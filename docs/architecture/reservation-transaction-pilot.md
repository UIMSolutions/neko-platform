# Account/plan reservation transaction pilot

ReservationTransactions.reserveCreating accepts a resolved account/plan scope,
authorized target subaccount, observed revision, and new creating instance.
The previous typed snapshot must exist and pass the Domains validators.
No empty-baseline fallback, duplicate identity replacement, quota reset or
blind retry is allowed. Only the target grant usage and appended instance
change; the full candidate (including bindings) is revalidated and stored by
one compare-and-swap. Provider invocation is explicitly outside this service.

IReservationSnapshotCodec defines the still-open lossless internal persistence
boundary. Public entity JSON cannot be used as a substitute (it deliberately
omits internal credential locators). The test double is volatile and only
demonstrates the application transaction with MemoryRevisionedDocumentStore.
Production requires a versioned schema, strict decoding, round-trip across
process restarts, scope authorization, migration/baseline loading, and
crash-recovery tests. No runtime wiring, new provider route, distributed
guarantee, or production-ready codec is introduced.

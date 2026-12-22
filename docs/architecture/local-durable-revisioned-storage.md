# Local durable revisioned storage (candidate)

LinuxFileRevisionedDocumentStore implements the same CAS port as the volatile
reference. It uses no new DUB dependencies. A SHA-256-derived filename avoids
interpreting the opaque scope key as a filesystem path; the stored key is
verified on every read. One stable per-key lock inode, Linux flock, and a
single revision+payload envelope protect cooperating processes using the
same pre-created service-owned local directory. Its absolute path and ancestors
must remain stable and protected against replacement throughout use.

A successful write fsyncs a new exclusively created owner-only file, renames
within the directory, then fsyncs the directory before releasing the lock.
All writers must use this protocol. Revision remains a canonical decimal
string so the full ulong range is preserved. Malformed files fail closed;
only ENOENT is treated as absence. Do not remove lock files while any writer
can use the directory. Separate deployment security domains need separate
protected directories and access controls.

The test fixture exercises two independent store objects, stale revisions,
reopening persisted records, key isolation, wrong-key and corrupt-file
rejection, and exhaustion at ulong.max without modifying the record.
The LDC platform CI additionally builds a test-only executable and runs eight
independent-process CAS races. Both workers read the same revision before a
barrier releases them, then exactly one must commit and one must conflict.
A fresh third process checks the winning record. This covers competing
creation and updates, not power-loss recovery or other filesystem types.
Crash-injection and operational tests remain required before production.
To run locally on Linux: `dub build --config=storage-process-test` followed
by `python3 backend/tests/revisioned_race.py build/revisioned-race-worker`.
A failure after rename can leave a committed record; re-read and reconcile
before retrying, including provider operations.

This is not distributed storage or a substitute for authorization, secure
provider adapters, or a full database transaction across multiple keys.
The application must still validate and atomically commit the complete
authorized account/plan reservation snapshot, including binding interlocks,
under one unambiguous key. Existing repositories and runtime are unchanged.

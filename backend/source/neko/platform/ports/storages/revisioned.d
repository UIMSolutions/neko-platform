// SPDX-License-Identifier: Apache-2.0
module neko.platform.ports.storages.revisioned;

/// An opaque immutable snapshot. Revision 0 denotes an absent record.
/// Payload encoding and scope authorization belong to the application adapter.
struct RevisionedDocument {
  ulong revision;
  string payload;

  bool exists() const pure nothrow @nogc @safe {
    return revision != 0;
  }
}

enum RevisionCommitStatus {
  conflict, // expected revision was stale
  committed,
  invalid, // empty key/payload
  exhausted // cannot advance the revision without overflow
}

struct RevisionCommitResult {
  RevisionCommitStatus status;
  ulong revision; // committed or current revision, when applicable
}

/// Distinct from IDocumentStore: read plus store is not a transaction.
/// An implementation must compare the expected revision and replace the
/// complete snapshot atomically for a key. Revision 0 is creation only.
/// Revisions never wrap or reset; deletion is not part of this port.
/// Keys are opaque, derived from trusted application scope, not user paths.
interface IRevisionedDocumentStore {
  RevisionedDocument readSnapshot(string key) @safe;
  RevisionCommitResult compareAndSwap(string key, ulong expectedRevision, string payload) @safe;
}

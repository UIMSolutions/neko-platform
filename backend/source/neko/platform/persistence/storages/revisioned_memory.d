// SPDX-License-Identifier: Apache-2.0
module neko.platform.persistence.storages.revisioned_memory;

import neko.platform.ports.storages.revisioned;

@safe:

/// Volatile contract reference. One monitor protects compare and replace
/// for all callers of this instance. This is not a durable or distributed
/// store; do not wire it into a production reservation path.
final class MemoryRevisionedDocumentStore : IRevisionedDocumentStore {
  private RevisionedDocument[string] documents;

  RevisionedDocument readSnapshot(string key) {
    if (key.length == 0)
      throw new Exception("Revisioned document key is required");
    synchronized (this) {
      return documents.get(key, RevisionedDocument.init);
    }
  }

  RevisionCommitResult compareAndSwap(string key, ulong expectedRevision, string payload) {
    if (key.length == 0 || payload.length == 0)
      return RevisionCommitResult(RevisionCommitStatus.invalid, 0);
    synchronized (this) {
      auto current = documents.get(key, RevisionedDocument.init);
      if (current.revision != expectedRevision)
        return RevisionCommitResult(RevisionCommitStatus.conflict, current.revision);
      if (current.revision == ulong.max)
        return RevisionCommitResult(RevisionCommitStatus.exhausted, current.revision);
      auto next = current.revision + 1;
      documents[key] = RevisionedDocument(next, payload);
      return RevisionCommitResult(RevisionCommitStatus.committed, next);
    }
  }
}

@safe unittest {
  import std.exception : assertThrown;
  auto concrete = new MemoryRevisionedDocumentStore;
  IRevisionedDocumentStore store = concrete;
  auto absent = store.readSnapshot("tenant-a/account/plan");
  assert(!absent.exists && absent.revision == 0);
  assertThrown(store.readSnapshot(""));
  assert(store.compareAndSwap("", 0, "{}").status == RevisionCommitStatus.invalid);
  assert(store.compareAndSwap("tenant-a/account/plan", 0, "").status == RevisionCommitStatus.invalid);
  auto created = store.compareAndSwap("tenant-a/account/plan", 0, `{"used":0}`);
  assert(created.status == RevisionCommitStatus.committed && created.revision == 1);

  // Two clients observe the same revision; only the first may commit.
  auto a = store.readSnapshot("tenant-a/account/plan");
  auto b = store.readSnapshot("tenant-a/account/plan");
  auto first = store.compareAndSwap("tenant-a/account/plan", a.revision, `{"used":1}`);
  assert(first.status == RevisionCommitStatus.committed && first.revision == 2);
  auto stale = store.compareAndSwap("tenant-a/account/plan", b.revision, `{"used":2}`);
  assert(stale.status == RevisionCommitStatus.conflict && stale.revision == 2);
  auto actual = store.readSnapshot("tenant-a/account/plan");
  assert(actual.revision == 2 && actual.payload == `{"used":1}`);
  assert(a.payload == `{"used":0}`); // previously read snapshot is unchanged
  assert(store.compareAndSwap("tenant-a/account/plan", 0, "{}").status == RevisionCommitStatus.conflict);

  auto other = store.compareAndSwap("tenant-b/account/plan", 0, `{"used":0}`);
  assert(other.status == RevisionCommitStatus.committed && other.revision == 1);
  assert(store.readSnapshot("tenant-a/account/plan").payload == `{"used":1}`);

  concrete.documents["limit"] = RevisionedDocument(ulong.max, "{}");
  assert(store.compareAndSwap("limit", ulong.max, "new").status == RevisionCommitStatus.exhausted);
  assert(store.readSnapshot("limit").revision == ulong.max);
}

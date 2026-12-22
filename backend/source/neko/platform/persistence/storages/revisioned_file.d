// SPDX-License-Identifier: Apache-2.0
module neko.platform.persistence.storages.revisioned_file;

import neko.platform.ports.storages.revisioned;

version (linux) {
  import core.stdc.errno : errno, EINTR, ENOENT;
  import core.sys.posix.fcntl : open, O_RDONLY, O_RDWR, O_WRONLY, O_CREAT, O_EXCL,
      O_CLOEXEC, O_NOFOLLOW, O_DIRECTORY;
  import core.sys.posix.unistd : close, read, write, fsync, unlink;
  import std.conv : to;
  import std.digest : toHexString, LetterCase;
  import std.digest.sha : sha256Of;
  import std.file : exists, rename;
  import std.path : absolutePath, buildPath;
  import std.string : toStringz;
  import std.uuid : randomUUID;
  import vibe.data.json : Json, parseJsonString;

  // Linux libc flock; distinct from fcntl record locks. The persistent lock
  // inode is never replaced/deleted while this storage directory is in use.
  private extern(C) int flock(int fd, int operation) nothrow @nogc;
  private enum lockExclusive = 2;
  private enum ownerReadWrite = 0x180; // 0600

  /// Local Linux filesystem reference, not a distributed database.
  /// The directory must already exist, be service-owned, non-shared with
  /// untrusted users, and reside on a filesystem supporting flock/rename/fsync.
  /// Every participating writer must use this port and the same directory.
  /// A different root is required for each deployment security boundary.
  final class LinuxFileRevisionedDocumentStore : IRevisionedDocumentStore {
    private string directory;

    this(string directory) @trusted {
      if (directory.length == 0)
        throw new Exception("Revisioned storage requires a pre-created directory");
      this.directory = absolutePath(directory);
      auto fd = open(this.directory.toStringz, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
      if (fd < 0)
        throw new Exception("Revisioned storage requires a pre-created directory, not a symlink");
      close(fd);
    }

    RevisionedDocument readSnapshot(string key) @trusted {
      if (key.length == 0)
        throw new Exception("Revisioned document key is required");
      auto stem = stemFor(key);
      auto lock = acquire(stem ~ ".lock");
      scope (exit) close(lock);
      return readLocked(stem ~ ".json", key);
    }

    RevisionCommitResult compareAndSwap(string key, ulong expectedRevision, string payload) @trusted {
      if (key.length == 0 || payload.length == 0)
        return RevisionCommitResult(RevisionCommitStatus.invalid, 0);
      auto stem = stemFor(key);
      auto lock = acquire(stem ~ ".lock");
      scope (exit) close(lock);
      auto current = readLocked(stem ~ ".json", key);
      if (current.revision != expectedRevision)
        return RevisionCommitResult(RevisionCommitStatus.conflict, current.revision);
      if (current.revision == ulong.max)
        return RevisionCommitResult(RevisionCommitStatus.exhausted, current.revision);

      auto next = current.revision + 1;
      auto envelope = Json.emptyObject;
      envelope["key"] = key;
      // Decimal string preserves the entire ulong range independently of JSON
      // integer representation. Validate canonical form on every read.
      envelope["revision"] = next.to!string;
      envelope["payload"] = payload;
      replaceDurably(stem ~ ".json", envelope.toString());
      return RevisionCommitResult(RevisionCommitStatus.committed, next);
    }

    private string stemFor(string key) {
      auto digest = sha256Of(cast(const(ubyte)[]) key);
      return buildPath(directory, toHexString!(LetterCase.lower)(digest).idup);
    }

    private static int acquire(string path) {
      auto fd = open(path.toStringz, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, ownerReadWrite);
      if (fd < 0) throw new Exception("Could not open reservation lock");
      while (flock(fd, lockExclusive) != 0) {
        if (errno == EINTR) continue;
        close(fd);
        throw new Exception("Could not acquire reservation lock");
      }
      return fd;
    }

    private static RevisionedDocument readLocked(string path, string key) {
      auto fd = open(path.toStringz, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
      if (fd < 0) {
        if (errno == ENOENT) return RevisionedDocument.init;
        throw new Exception("Could not read reservation snapshot");
      }
      scope (exit) close(fd);
      char[] data;
      char[8192] buffer;
      while (true) {
        auto n = read(fd, buffer.ptr, buffer.length);
        if (n == 0) break;
        if (n < 0) {
          if (errno == EINTR) continue;
          throw new Exception("Reservation snapshot read failed");
        }
        data ~= buffer[0 .. cast(size_t) n];
      }
      auto envelope = parseJsonString(data.idup);
      if (envelope.type != Json.Type.object || envelope["key"].get!string != key)
        throw new Exception("Reservation snapshot key mismatch or malformed document");
      auto revisionText = envelope["revision"].get!string;
      auto revision = revisionText.to!ulong;
      auto payload = envelope["payload"].get!string;
      if (revision == 0 || revision.to!string != revisionText || payload.length == 0)
        throw new Exception("Malformed reservation snapshot");
      return RevisionedDocument(revision, payload);
    }

    private static void syncFd(int fd, string message) {
      while (fsync(fd) != 0) {
        if (errno == EINTR) continue;
        throw new Exception(message);
      }
    }

    private void replaceDurably(string target, string data) {
      auto temp = target ~ "." ~ randomUUID().toString ~ ".tmp";
      auto tempPath = temp.toStringz;
      auto fd = open(tempPath, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW,
          ownerReadWrite);
      if (fd < 0) throw new Exception("Could not create reservation snapshot temporary file");
      bool replaced;
      scope (exit) {
        if (fd >= 0) close(fd);
        // libc unlink returns an error code rather than throwing. Keep the
        // original failure visible, and do not allocate during cleanup.
        if (!replaced) unlink(tempPath);
      }
      size_t offset;
      while (offset < data.length) {
        auto n = write(fd, data.ptr + offset, data.length - offset);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) throw new Exception("Reservation snapshot write failed");
        offset += cast(size_t) n;
      }
      syncFd(fd, "Reservation snapshot file sync failed");
      auto closed = close(fd);
      fd = -1;
      if (closed != 0) throw new Exception("Reservation snapshot close failed");

      // Same-directory rename publishes the full record atomically.
      rename(temp, target);
      replaced = true;
      auto dirFd = open(directory.toStringz, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
      if (dirFd < 0) throw new Exception("Reservation snapshot directory open failed");
      scope (exit) close(dirFd);
      syncFd(dirFd, "Reservation snapshot directory sync failed");
      // If an exception occurs after rename, outcome is uncertain; caller must
      // read and reconcile rather than blindly retry a provider operation.
    }
  }

  @safe unittest {
    import std.exception : assertThrown;
    import std.file : tempDir, mkdirRecurse, rmdirRecurse, writeFile = write;
    auto directory = buildPath(tempDir, "neko-revisioned-" ~ randomUUID().toString);
    () @trusted { mkdirRecurse(directory); }();
    scope (exit) () @trusted { if (directory.exists) rmdirRecurse(directory); }();

    auto first = new LinuxFileRevisionedDocumentStore(directory);
    auto second = new LinuxFileRevisionedDocumentStore(directory);
    enum key = "tenant/001:account/plan";
    assert(!first.readSnapshot(key).exists);
    assert(first.compareAndSwap(key, 0, "{}").status == RevisionCommitStatus.committed);
    assert(second.readSnapshot(key).revision == 1);
    auto a = first.readSnapshot(key);
    auto b = second.readSnapshot(key);
    assert(first.compareAndSwap(key, a.revision, `{"used":1}`).revision == 2);
    assert(second.compareAndSwap(key, b.revision, `{"used":2}`).status == RevisionCommitStatus.conflict);
    // A fresh object recovers the committed state from disk.
    auto reopened = new LinuxFileRevisionedDocumentStore(directory);
    assert(reopened.readSnapshot(key) == RevisionedDocument(2, `{"used":1}`));
    assert(reopened.compareAndSwap("tenant/002:account/plan", 0, "{}").revision == 1);
    assert(reopened.readSnapshot(key).revision == 2);
    assert(reopened.compareAndSwap(key, 0, "{}").status == RevisionCommitStatus.conflict);
    assert(reopened.compareAndSwap(key, 2, "").status == RevisionCommitStatus.invalid);

    // The full ulong range must round-trip without wrapping or replacing data.
    enum fullKey = "tenant/full";
    () @trusted {
      writeFile(reopened.stemFor(fullKey) ~ ".json",
        `{"key":"tenant/full","revision":"18446744073709551615","payload":"last"}`);
    }();
    assert(reopened.readSnapshot(fullKey) == RevisionedDocument(ulong.max, "last"));
    auto exhausted = reopened.compareAndSwap(fullKey, ulong.max, "new");
    assert(exhausted.status == RevisionCommitStatus.exhausted && exhausted.revision == ulong.max);
    assert(reopened.readSnapshot(fullKey) == RevisionedDocument(ulong.max, "last"));

    // A valid envelope at the wrong key must also fail closed.
    () @trusted {
      writeFile(reopened.stemFor(key) ~ ".json",
        `{"key":"different-key","revision":"2","payload":"wrong"}`);
    }();
    assertThrown(reopened.readSnapshot(key));
    assertThrown(reopened.compareAndSwap(key, 0, "{}"));

    // Corruption is not treated as an absent snapshot.
    () @trusted { writeFile(reopened.stemFor(key) ~ ".json", "not-json"); }();
    assertThrown(reopened.readSnapshot(key));
    assertThrown(reopened.compareAndSwap(key, 0, "{}"));
  }
}

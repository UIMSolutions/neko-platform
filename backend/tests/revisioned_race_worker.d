// SPDX-License-Identifier: Apache-2.0
// Test-only executable, never included in the platform runtime.
module revisioned_race_worker;

import neko.platform.persistence.storages.revisioned_file : LinuxFileRevisionedDocumentStore;
import neko.platform.ports.storages.revisioned : RevisionCommitStatus;
import std.stdio : stdin, stdout, writeln;
import std.string : strip;

int main(string[] args) {
  if (args.length != 5)
    return 2;
  auto storage = new LinuxFileRevisionedDocumentStore(args[2]);
  auto snapshot = storage.readSnapshot(args[3]);
  if (args[1] == "read") {
    writeln(snapshot.revision, "\t", snapshot.payload);
    return 0;
  }
  if (args[1] != "race")
    return 2;

  // The driver waits for both workers to read before releasing either.
  writeln("ready\t", snapshot.revision);
  stdout.flush();
  if (stdin.readln.strip != "go")
    return 2;
  auto result = storage.compareAndSwap(args[3], snapshot.revision, args[4]);
  final switch (result.status) {
    case RevisionCommitStatus.committed:
      writeln("committed\t", result.revision);
      return 0;
    case RevisionCommitStatus.conflict:
      writeln("conflict\t", result.revision);
      return 0;
    case RevisionCommitStatus.invalid:
    case RevisionCommitStatus.exhausted:
      return 3;
  }
}

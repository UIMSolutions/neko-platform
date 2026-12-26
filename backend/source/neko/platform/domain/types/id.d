/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.domain.types.id;

import uim.foundation.core.datatypes.identifiers.typed : StringId;

@safe:

/// Compatibility adapter for the platform's existing string-backed ID contract.
/// Foundation owns the typed value and assignment invariants. An empty legacy
/// value maps to an unassigned identifier; persisted/API values remain strings.
struct Id(string kind) {
  private StringId!kind identifier;

  this(string text) {
    value = text;
  }

  @property string value() const {
    return identifier.isAssigned ? identifier.value : "";
  }

  @property void value(string text) {
    if (text.length == 0)
      identifier = StringId!kind.init;
    else
      identifier = StringId!kind.fromValue(text);
  }

  bool isEmpty() const pure nothrow @nogc {
    return !identifier.isAssigned;
  }

  string toString() const {
    return value;
  }
}

alias ServiceId = StringId!"Service";
alias TransferId = StringId!"Transfer";
/// Web user account (not UserId: uim.service already defines that name).
alias AccountId = StringId!"Account";

/// A file of a subaccount's library.
alias FileId = StringId!"File";

unittest {
  static assert(!is(ServiceId == TransferId));
  static assert(!__traits(compiles, { ServiceId s; TransferId t; s = t; }));
  import std.exception : assertThrown;
  assert(!ServiceId.init.isAssigned);
  assertThrown(ServiceId.init.value());
  auto sid = ServiceId("000123");
  assert(sid.value == "000123" && sid.toString == "000123");
  assert(sid == ServiceId("000123"));
  sid.value = "service-456";
  assert(sid.isAssigned && sid.value == "service-456");
  assertThrown(sid.value(""));
  assert(sid.isAssigned && sid.value == "service-456");
  sid = ServiceId.init;
  assert(!sid.isAssigned && sid == ServiceId.init);
  assert(TransferId("transfer-456").value == "transfer-456");
  assert(AccountId("admin").value == "admin");
  assert(FileId("file-1").value == "file-1");
}

///
unittest {
  ServiceId sid;
  sid = "service-123";
  assert(sid.isAssigned);

  TransferId tid;
  tid = "transfer-456";
  assert(tid.isAssigned);
}

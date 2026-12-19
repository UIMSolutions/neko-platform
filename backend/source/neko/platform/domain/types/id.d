/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.domain.types.id;

import std.algorithm : all, canFind, startsWith;
import std.ascii : isAlphaNum;
import std.string : strip;
import neko.platform.domain.exceptions;
import uim.foundation.core.datatypes.identifiers.typed;

@safe:

/// Strongly typed identifier, so a ServiceId is never passed as a TransferId.
// struct Id(string kind) {
//   string value;

//   bool isEmpty() const pure nothrow {
//     return value.length == 0;
//   }

//   string toString() const pure nothrow {
//     return value;
//   }
// }

alias ServiceId = StringId!"service";
alias TransferId = StringId!"transfer";
/// Web user account (not UserId: uim.service already defines that name).
alias AccountId = StringId!"account";

///
unittest {
  ServiceId sid;
  sid.value = "service-123";
  assert(!sid.isEmpty());

  TransferId tid;
  tid.value = "transfer-456";
  assert(!tid.isEmpty());
}
/// A file of a subaccount's library.
alias FileId = Id!"file";

@safe unittest {
    import uim.foundation.core.identifiers : FoundationId = Id;
    static assert(is(ServiceId == FoundationId!"service"));
    static assert(!is(ServiceId == TransferId));
    auto id = ServiceId("000123");
    assert(id.value == "000123");
    id.value = "000456";
    assert(id.toString() == "000456");
    assert(ServiceId.init.isEmpty());
}

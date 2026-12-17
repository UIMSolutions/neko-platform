/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.domain.types.id;

public import uim.foundation.core.identifiers : Id;

@safe:

alias ServiceId = Id!"service";
alias TransferId = Id!"transfer";
/// Web user account (not UserId: uim.service already defines that name).
alias AccountId = Id!"account";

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

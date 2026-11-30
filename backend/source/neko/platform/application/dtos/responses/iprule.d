/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.iprule;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

struct IpRuleDto {
  string id;
  string network;
  string action;
  string scope_;
  string note;
  string createdBy;
  string createdAt;
}

IpRuleDto toDto(const IpRule r) {
  return IpRuleDto(r.id.value, r.network.toString, r.action.to!string, r.scope_.to!string, r.note, r.createdBy,
    isoTime(r.createdAt));
}

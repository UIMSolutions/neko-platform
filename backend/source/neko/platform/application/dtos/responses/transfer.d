/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.transfer;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

struct TransferDto {
  string id;
  string name;
  string direction;
  string sourceDomain;
  string targetDomain;
  string status;
  string checksum;
  long size;
  string reason;
  string createdBy;
  string createdAt;
}

TransferDto toDto(const TransferPackage t) {
  TransferDto d;
  d.id = t.id.value;
  d.name = t.name;
  d.direction = t.direction.to!string;
  d.sourceDomain = t.sourceDomain.label;
  d.targetDomain = t.targetDomain.label;
  d.status = t.status.to!string;
  d.checksum = t.checksum;
  d.size = cast(long) t.size;
  d.reason = t.reason;
  d.createdBy = t.createdBy;
  d.createdAt = isoTime(t.createdAt);
  return d;
}

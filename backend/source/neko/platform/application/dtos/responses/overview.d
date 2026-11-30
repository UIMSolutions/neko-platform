/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.overview;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

struct OverviewDto {
  string domain;
  bool canExport;
  bool canImport;
  string[] exportTargets;
  long serviceCount;
  long activeServices;
  long servicesDown;
  long transferCount;
  long outboundTransfers;
  long inboundTransfers;
  long rejectedTransfers;
  string environment;
}

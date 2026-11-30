/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.entitlementrow;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// One service plan at one node of the hierarchy.
struct EntitlementRowDto {
  string plan;
  string service;
  string unit;
  /// `unlimited` (-1) = pay per use.
  long quota;
  /// Taken by the consumers below (directories with entitlements, subaccounts).
  long assignedBelow;
  /// A consumer below takes it without limit.
  bool unlimitedBelow;
  /// quota − assignedBelow; -1 if unlimited.
  long available;
  /// Subaccounts: used this month in billing units; -1 = not measured.
  double used = -1;
  bool overQuota;
}

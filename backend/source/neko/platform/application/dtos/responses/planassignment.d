/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.planassignment;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// The quotas of a plan per subaccount (in column order).
struct PlanAssignmentDto {
  ServicePlan plan;
  /// Per subaccount: quota, `unlimited`, or 0 when `entitled` is false.
  long[] quotas;
  bool[] entitled;
  size_t entitledCount;
}

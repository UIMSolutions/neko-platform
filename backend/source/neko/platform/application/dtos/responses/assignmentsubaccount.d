/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.assignmentsubaccount;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// A subaccount as a column of the assignment matrix.
struct AssignmentSubaccountDto {
  string key;
  string name;
  string directory;
  string stage;
  string region;
  /// Has every service (its list is empty).
  bool allServices;
  size_t assignedServices;
}

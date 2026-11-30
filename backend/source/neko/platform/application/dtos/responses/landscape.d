/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.landscape;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// The landscape of the platform for a given month, including tree structure, service plans, issues, and advice.
struct LandscapeDto {
  string month;
  string currency;
  TreeItemDto[] tree;
  ServicePlan[] plans;
  LandscapeIssue[] issues;
  Advice[] advice;
  double monthCost = 0;
  long subaccounts;
  long directories;
}

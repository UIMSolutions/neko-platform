/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.serviceassignments;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// Services × subaccounts, with the entitlements per service.
struct ServiceAssignmentsDto {
  AssignmentSubaccountDto[] subaccounts;
  /// One row per service; cells in subaccount order.
  ServiceRow[] services;
  /// Every plan with its quotas per subaccount; plans of services with
  /// access rights first.
  PlanAssignmentDto[] plans;
  string currency;
}

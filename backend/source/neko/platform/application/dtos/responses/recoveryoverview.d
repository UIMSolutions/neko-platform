/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.recoveryoverview;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// Disaster recovery of every subaccount of the global account.
struct RecoveryOverviewDto {
  RecoveryDto[] subaccounts;
  long protectedCount;
  long unprotectedCount;
  long failedOverCount;
  long misconfiguredCount;
  /// Production subaccounts without a plan.
  long unprotectedProduction;
  RecoveryStrategyDto[] strategies;
  RegionInfo[] regions;
}

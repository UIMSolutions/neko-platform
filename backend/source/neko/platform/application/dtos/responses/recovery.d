/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.recovery;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// The disaster recovery of one subaccount.
struct RecoveryDto {
  string subaccount;
  string name;
  string directory;
  string stage;
  string domain;
  string primaryRegion;
  string primaryLabel;
  string secondaryRegion;
  string secondaryLabel;
  /// The region serving now.
  string activeRegion;
  bool enabled;
  /// RecoveryStrategyDto.key
  string strategy;
  string strategyLabel;
  long rpoMinutes;
  long rtoMinutes;
  bool failedOver;
  string lastFailoverAt;
  string lastDrillAt;
  /// "protected" | "unprotected" | "failed-over" | "misconfigured"
  string status;
  /// Rule violations and warnings of the plan.
  RecoveryIssue[] issues;
  RecoveryAdvice[] advice;
  /// Newest first.
  RecoveryEventDto[] history;
  bool canFailover;
  bool canFailback;
  bool canDrill;
}

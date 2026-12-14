/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.domain.entities.recoveryplan;

import std.algorithm : canFind, startsWith;
import std.conv : to;
import std.datetime.systime : SysTime;
import std.string : strip, toLower;
import neko.platform.domain.entities.recovery : RecoveryStrategy, RecoveryEvent, maxRecoveryHistory;
import neko.platform.domain.enumerations.security : SecurityDomain;
import neko.platform.domain.exceptions;

@safe:

/// The disaster recovery set-up of a subaccount. Disabled = unprotected.
struct RecoveryPlan {
  bool enabled;
  string secondaryRegion;
  RecoveryStrategy strategy = RecoveryStrategy.warmStandby;
  long rpoMinutes = 15;
  long rtoMinutes = 60;
  /// Running in the secondary region.
  bool failedOver;
  SysTime lastFailoverAt;
  SysTime lastDrillAt;
  /// Newest first.
  RecoveryEvent[] history;

  RecoveryPlan copy() const pure nothrow {
    return RecoveryPlan(enabled, secondaryRegion, strategy, rpoMinutes, rtoMinutes, failedOver, lastFailoverAt,
      lastDrillAt, history.dup);
  }

  /// Adds to the history (newest first), forgetting the oldest entries.
  void record(RecoveryEvent e) pure nothrow {
    history = e ~ history;
    if (history.length > maxRecoveryHistory)
      history = history[0 .. maxRecoveryHistory];
  }
}

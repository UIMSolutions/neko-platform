/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.treeitem;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// A line of the hierarchy tree.
struct TreeItemDto {
  string node;
  string kind;
  string key;
  string name;
  /// 0 = global account
  int level;
  string stage;
  string region;
  string domain;
  string subdomain;
  bool manageEntitlements;
  bool manageAuthorizations;
  size_t errors;
  size_t warnings;
  size_t advice;
  /// Subaccounts in the subtree (directories).
  size_t subaccounts;
  size_t tenants;
  /// Subaccounts: disaster recovery status and the region serving now.
  string recoveryStatus;
  string activeRegion;
  double monthCost = 0;
}

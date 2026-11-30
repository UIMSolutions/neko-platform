/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.node;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// A node of the hierarchy with all its details, including subaccount, directory, and global account information.
/// This includes information about the global account, directories, subaccounts, entitlements, role collections, and associated landscape issues and advice.
struct NodeDto {
  /// "global" | "directory" | "subaccount"
  string kind;
  /// "global", "directory:<key>", "subaccount:<key>"
  string node;
  string key;
  string name;
  string description;
  // global account
  string subdomainPrefix;
  string subdomainPattern;
  string contract;
  string currency;
  string[] admins;
  // directories
  string parent;
  bool manageEntitlements;
  bool manageAuthorizations;
  string owner;
  size_t depth;
  // subaccounts
  string directory;
  string region;
  string regionLabel;
  string subdomain;
  string purpose;
  string stage;
  string domain;
  /// Subaccounts: disaster recovery ("protected", "unprotected",
  /// "failed-over", "misconfigured") and the region serving now.
  string recoveryStatus;
  string secondaryRegion;
  string activeRegion;
  /// Subaccounts: files in the library and their bytes.
  long files;
  long fileBytes;
  bool betaFeatures;
  /// Subaccounts: the user group and the assigned services ([] = every
  /// service); `admins` holds the subaccount administrators.
  string[] members;
  string[] services;
  /// Subaccounts: tenants with their spaces.
  Tenant[] tenants;
  /// Own cost center ("" = inherited) and the one that applies.
  string costCenter;
  string effectiveCostCenter;
  /// Where it draws entitlements from ("global", "directory:<key>"); "" for the global account.
  string entitlementSource;
  EntitlementRowDto[] entitlements;
  RoleCollection[] roleCollections;
  InheritedRoleCollectionDto[] inherited;
  /// Node ids of the direct children.
  string[] children;
  LandscapeIssue[] issues;
  Advice[] advice;
  /// Costs of the subtree in the month.
  double monthCost = 0;
  string createdAt;
  string modifiedAt;
}

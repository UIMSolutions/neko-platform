/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.domain.entities.rolecollection;

import std.algorithm : any, all, canFind, count, countUntil, filter, map, sort, sum, uniq;
import std.array : array, join, replace;
import std.ascii : isDigit, isLower;
import std.conv : to;
import std.datetime.systime : SysTime;
import std.string : split, strip, toLower;
import neko.platform.domain.enumerations.rights : accessRights;
import neko.platform.domain.enumerations.security : SecurityDomain;
import neko.platform.domain.exceptions;
import neko.platform.domain.entities;

@safe:

/// A named set of access rights with its members, valid at one level (and,
/// for the global account and directories, for everything below).
struct RoleCollection {
  string name;
  string description;
  /// Access right keys ("files.manage").
  string[] rights;
  /// User names.
  string[] members;

  RoleCollection copy() const pure nothrow {
    return RoleCollection(name, description, rights.dup, members.dup);
  }
}

private RoleCollection[] copyAll(const(RoleCollection)[] list) pure nothrow {
  RoleCollection[] r;
  foreach (x; list)
    r ~= x.copy;
  return r;
}

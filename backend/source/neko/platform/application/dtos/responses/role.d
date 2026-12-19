/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.role;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// A role and the access rights it grants.
struct RoleDto {
  string name;
  string label;
  string description;
  /// Access right keys.
  string[] rights;
  bool builtIn;
  /// The administrator role: always every right, not editable.
  bool locked;
  /// Number of accounts holding the role.
  long members;
  string createdAt;
  string modifiedAt;

  bool grants(string right) const pure nothrow {
    import std.algorithm : canFind;

    return rights.canFind(right);
  }
}

RoleDto toDto(const PlatformRole r, long members) {
  import std.algorithm : map;
  import std.array : array;

  RoleDto d;
  d.name = r.name.value;
  d.label = r.label;
  d.description = r.description;
  d.rights = r.effectiveRights.map!(x => x.key).array;
  d.builtIn = r.builtIn;
  d.locked = r.isAdministrator;
  d.members = members;
  d.createdAt = isoTime(r.createdAt);
  d.modifiedAt = isoTime(r.modifiedAt);
  return d;
}

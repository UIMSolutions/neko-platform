/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.user;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// A web user account; the password hash never leaves the application layer.
struct UserDto {
  string id;
  string userName;
  string displayName;
  string email;
  /// PlatformRole names.
  string[] roles;
  /// Effective access right keys: the union of the rights of the roles.
  string[] rights;
  bool active;
  string createdAt;
  string modifiedAt;
  string lastLoginAt;
  string passwordChangedAt;

  bool hasRole(string name) const pure nothrow {
    import std.algorithm : canFind;

    return roles.canFind(name);
  }

  /// True if the account holds the right ("users.manage").
  bool can(string right) const pure nothrow {
    import std.algorithm : canFind;

    return rights.canFind(right);
  }

  string label() const pure nothrow {
    return displayName.length > 0 ? displayName : userName;
  }
}

UserDto toDto(const UserAccount a) {
  UserDto d;
  d.id = a.id.value;
  d.userName = a.userName.value;
  d.displayName = a.displayName;
  d.email = a.email;
  d.roles = a.roles.dup;
  d.active = a.active;
  d.createdAt = isoTime(a.createdAt);
  d.modifiedAt = isoTime(a.modifiedAt);
  d.lastLoginAt = isoTime(a.lastLoginAt);
  d.passwordChangedAt = isoTime(a.passwordChangedAt);
  return d;
}

/// With the effective rights, resolved against `roles` (all roles).
UserDto toDto(const UserAccount a, const(PlatformRole)[] roles) {
  import std.algorithm : map;
  import std.array : array;

  auto d = toDto(a);
  d.rights = effectiveRights(a.roles, roles).map!(x => x.key).array;
  return d;
}

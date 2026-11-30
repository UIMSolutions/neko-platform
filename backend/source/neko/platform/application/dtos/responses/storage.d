/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.storage;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

struct StorageDto {
  /// Every subaccount (also those without files), by key; then libraries of
  /// subaccounts that no longer exist.
  SubaccountStorageDto[] subaccounts;
  long files;
  long bytes;
  /// Free bytes on the volume; -1 if unknown.
  long available;
  string location;
}

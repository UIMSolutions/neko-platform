/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.billrow;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// A row of the bill: a node with its total; subaccounts with their lines.
struct BillRowDto {
  string node;
  string kind;
  string key;
  string name;
  int level;
  string costCenter;
  double total = 0;
  ChargeLine[] lines;
  long requests;
  long bytesOut;
  long storageBytes;
}

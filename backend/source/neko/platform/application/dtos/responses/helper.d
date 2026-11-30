/****************************************************************************************************************
* Copyright: © 2018-2026 Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
* License: Subject to the terms of the Apache 2.0 license, as written in the included LICENSE.txt file.
* Authors: Ozan Nurettin Süel (aka UI-Manufaktur UG *R.I.P*)
*****************************************************************************************************************/
module neko.platform.application.dtos.responses.helper;

import std.conv : to;
import std.datetime.date : DateTime;
import std.datetime.systime : SysTime;
import neko.platform.domain;
import neko.platform.application.dtos;

@safe:

/// ISO 8601 in UTC with fixed millisecond precision ("2026-11-16T21:25:30.885Z"),
/// so timestamps also sort correctly as text; "" for unset timestamps.
string isoTime(SysTime time) {
  import std.datetime.date : DateTime;
  import std.format : format;

  if (time == SysTime.init)
    return "";
  auto utc = time.toUTC;
  return (cast(DateTime) utc).toISOExtString ~ format(".%03dZ", utc.fracSecs.total!"msecs");
}

///
unittest {
  import std.datetime.timezone : UTC;
  import core.time : usecs;

  auto t = SysTime(DateTime(2026, 11, 16, 21, 25, 30), 885_407.usecs, UTC());
  assert(isoTime(t) == "2026-11-16T21:25:30.885Z");
  assert(isoTime(SysTime(DateTime(2026, 1, 2, 3, 4, 5), UTC())) == "2026-01-02T03:04:05.000Z");
  assert(isoTime(SysTime.init) == "");
}

/// 1536 → "1.5 KB"
string byteSize(long bytes) pure {
  import std.format : format;

  if (bytes < 0)
    return "–";
  if (bytes < 1024)
    return format("%s B", bytes);
  immutable units = ["KB", "MB", "GB", "TB"];
  double v = bytes;
  size_t u;
  for (v /= 1024; v >= 1024 && u + 1 < units.length; v /= 1024)
    u++;
  return format(v < 10 ? "%.1f %s" : "%.0f %s", v, units[u]);
}
///
unittest {
  assert(byteSize(0) == "0 B" && byteSize(1536) == "1.5 KB" && byteSize(50 * 1024 * 1024) == "50 MB");
}

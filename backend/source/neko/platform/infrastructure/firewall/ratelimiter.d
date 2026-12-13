module neko.platform.infrastructure.firewall.ratelimiter;

import core.time : Duration, minutes;
import std.algorithm : among, any, canFind, endsWith, startsWith;
import std.array : replace;
import std.datetime.systime : SysTime;
import std.regex : Regex, matchFirst, regex;
import std.string : indexOf, strip, toLower;
import std.uni : isWhite;

@safe:

/// At most `perMinute` requests per client and minute (fixed one-minute
/// windows). 0 = no limit.
class RateLimiter {
  private struct Window {
    long minute;
    long count;
  }

  private Window[string] windows;
  private long perMinute;
  private size_t maxClients;
  private long lastPrunedMinute = long.min;

  this(long perMinute, size_t maxClients = 50_000) {
    this.perMinute = perMinute;
    this.maxClients = maxClients;
  }

  long limit() const pure nothrow {
    return perMinute;
  }

  /// Count a request; false if the client is over its limit.
  bool allow(string client, SysTime now) nothrow {
    if (perMinute <= 0)
      return true;
    auto minute = now.stdTime / 600_000_000L;
    if (minute != lastPrunedMinute) {
      prune(minute);
      lastPrunedMinute = minute;
    }
    auto w = client in windows;
    if (w is null || w.minute != minute) {
      // Fail closed for new clients when the tracking budget is exhausted.
      if (windows.length >= maxClients)
        return false;
      windows[client] = Window(minute, 1);
      return true;
    }
    if (w.count >= perMinute)
      return false;
    ++w.count;
    return true;
  }

  private void prune(long minute) nothrow {
    string[] old;
    foreach (k, w; windows)
      if (w.minute != minute)
        old ~= k;
    foreach (k; old)
      windows.remove(k);
  }
}

/// Bound memory even when many distinct clients arrive in one minute.
unittest {
  auto t = SysTime.fromISOExtString("2026-11-20T10:00:05Z");
  auto limiter = new RateLimiter(2, 2);
  assert(limiter.allow("a", t));
  assert(limiter.allow("b", t));
  assert(!limiter.allow("c", t));
  assert(limiter.allow("a", t));
  assert(!limiter.allow("a", t));
  assert(limiter.allow("c", t + 1.minutes));
  assert(limiter.allow("a", t + 1.minutes));
  assert(!limiter.allow("b", t + 1.minutes));
  assert(new RateLimiter(0, 0).allow("a", t));
}

module neko.platform.infrastructure.firewall.banlist;

import core.time : Duration, minutes;
import std.algorithm : among, any, canFind, endsWith, startsWith;
import std.array : replace;
import std.datetime.systime : SysTime;
import std.regex : Regex, matchFirst, regex;
import std.string : indexOf, strip, toLower;
import std.uni : isWhite;
import neko.platform.infrastructure.firewall.ban;

@safe:

/// Bans clients that keep violating the rules: `threshold` findings within
/// `window` ban the client for `duration`. 0 = no automatic bans.
class BanList {
  private SysTime[][string] strikes;
  private Ban[string] bans;
  private long threshold;
  private Duration window, duration;
  private size_t maxStrikeClients;
  private SysTime lastSweep;
  private bool swept;

  this(long threshold, Duration duration, Duration window = 10.minutes,
      size_t maxStrikeClients = 50_000) {
    this.threshold = threshold;
    this.duration = duration;
    this.window = window;
    this.maxStrikeClients = maxStrikeClients;
  }

  /// Count a violation; true if it caused a ban.
  bool strike(string client, SysTime now, string reason) nothrow {
    if (threshold <= 0 || client.length == 0)
      return false;
    sweep(now);
    Ban existing;
    if (isBanned(client, now, existing))
      return false;
    if (client !in strikes && strikes.length >= maxStrikeClients)
      return false;
    SysTime[] recent;
    auto previous = client in strikes;
    foreach (t; previous ? *previous : null)
      if (now - t < window)
        recent ~= t;
    recent ~= now;
    if (recent.length >= threshold) {
      strikes.remove(client);
      bans[client] = Ban(client, now, now + duration, reason);
      return true;
    }
    strikes[client] = recent;
    return false;
  }

  void ban(string client, SysTime now, Duration length, string reason) nothrow {
    sweep(now);
    strikes.remove(client);
    bans[client] = Ban(client, now, now + length, reason, true);
  }

  bool unban(string client) nothrow {
    strikes.remove(client);
    return bans.remove(client);
  }

  bool isBanned(string client, SysTime now, out Ban ban) nothrow {
    if (client in bans) {
      auto b = bans[client];
      if (now < b.until) {
        ban = b;
        return true;
      }
      bans.remove(client);
    }
    return false;
  }

  /// Periodic cleanup, including clients that never return.
  private void sweep(SysTime now) nothrow {
    if (swept && now >= lastSweep && now - lastSweep < 1.minutes)
      return;
    swept = true;
    lastSweep = now;
    string[] expired;
    foreach (client, times; strikes) {
      bool recent;
      foreach (t; times)
        if (now - t < window) {
          recent = true;
          break;
        }
      if (!recent)
        expired ~= client;
    }
    foreach (client; expired)
      strikes.remove(client);
    expired = null;
    foreach (client, entry; bans)
      if (now >= entry.until)
        expired ~= client;
    foreach (client; expired)
      bans.remove(client);
  }

  /// Current bans, the newest first.
  Ban[] active(SysTime now) {
    import std.algorithm;
    import std.array;

    sweep(now);
    Ban[] list = bans.byValue.filter!(b => now < b.until).array;
    list.sort!((a, b) => a.since > b.since);
    return list;
  }
}

/// Expired strikes free tracking capacity; active manual bans survive cleanup.
unittest {
  auto t = SysTime.fromISOExtString("2026-11-20T10:00:05Z");
  auto list = new BanList(2, 15.minutes, 10.minutes, 1);
  assert(!list.strike("a", t, "test"));
  assert(!list.strike("b", t, "test"));
  assert(list.strikes.length == 1);
  list.ban("manual", t, 60.minutes, "operator");
  list.ban("expired", t, 1.minutes, "operator");
  assert(list.active(t + 11.minutes).length == 1);
  assert(list.bans.length == 1 && list.strikes.length == 0);
  assert(!list.strike("b", t + 11.minutes, "test"));
  assert(list.strike("b", t + 11.minutes, "test"));
  assert(!list.strike("manual", t + 11.minutes, "test"));
  Ban existing;
  assert(list.isBanned("manual", t + 11.minutes, existing) && existing.manual);
}

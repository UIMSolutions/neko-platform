// SPDX-License-Identifier: Apache-2.0
module neko.platform.iam.session;

import neko.platform.iam.access;
import neko.security.evidence : ITrustedClock;
import neko.security.policy : validToken;
import std.exception : enforce;

@safe:

/// Single-owner runtime cache for one session. Only the trusted session
/// manager may install already authenticated grants or advance revocation.
/// Give consumers only the SessionPort view. Never deserialize from HTTP.
final class SessionSlot : SessionPort {
    private ITrustedClock clock;
    private Session lease;
    private string tenant, domain, subject, device, sessionId;
    private Application application;
    private ulong revision;
    private long highWater;
    private long offlineSeconds;

    this(ITrustedClock clock, Binding scope_, string subject, string device, string sessionId,
         ulong lastRevision, long lastTime, long offlineSeconds) {
        enforce(clock !is null && scope_.valid() && validToken(subject) && validToken(device) &&
            validToken(sessionId) && lastTime >= 0 && offlineSeconds >= 0, "Invalid session slot");
        this.clock = clock;
        this.tenant = scope_.tenant;
        this.domain = scope_.domain;
        this.application = scope_.application;
        this.subject = subject;
        this.device = device;
        this.sessionId = sessionId;
        revision = lastRevision;
        highWater = lastTime;
        this.offlineSeconds = offlineSeconds;
    }

    private bool fresh(const ref Session grant) {
        long now;
        try {
            if (!clock.tryNow(now) || now <= 0 || now < highWater) return false;
        } catch (Exception) { return false; }
        highWater = now;
        return grant.active && grant.verifiedAt > 0 && grant.verifiedAt <= now &&
            now < grant.expiresAt && (grant.mode == Mode.online ||
            (grant.mode == Mode.offline && grant.allowOffline &&
                now - grant.verifiedAt < offlineSeconds));
    }

    bool install(Session grant) {
        if (grant.tenant != tenant || grant.domain != domain || grant.application != application ||
            grant.sessionId != sessionId || grant.subject != subject || grant.device != device ||
            grant.revision <= revision) return false;
        revision = grant.revision;
        lease = Session.init;
        if (!fresh(grant)) return false;
        grant.platformRights = grant.platformRights.dup;
        lease = grant;
        return true;
    }

    /// The caller records the revision durably outside this in-memory cache.
    bool revoke(ulong atRevision) {
        if (!atRevision || atRevision < revision) return false;
        revision = atRevision;
        lease = Session.init;
        return true;
    }

    /// Called on disconnect and on reconnect. A change of connectivity is
    /// never evidence of authority. Require a new grant for the next mode.
    void invalidate() { lease = Session.init; }

    bool current(out Session result) {
        if (!fresh(lease)) {
            invalidate();
            return false;
        }
        result = lease;
        result.platformRights = lease.platformRights.dup;
        return true;
    }
}

unittest {
    final class Clock : ITrustedClock {
        long time = 101;
        bool tryNow(out long now) { now = time; return true; }
    }
    auto clock = new Clock;
    auto route = Binding("001", "restricted", Application.platform, Mode.offline, "", "page", "users.read");
    auto slot = new SessionSlot(clock, route, "alice", "device", "session", 3, 100, 30);
    auto grant = Session("alice", "001", "restricted", "device", "session",
        Application.platform, Mode.offline, 100, 1000, 4, true, true, ["users.read"]);
    Session copy;
    assert(!slot.current(copy));
    assert(slot.install(grant));
    grant.platformRights[0] = "users.manage";
    assert(slot.current(copy) && copy.platformRights == ["users.read"]);
    copy.platformRights[0] = "users.manage";
    assert(slot.current(copy) && copy.platformRights == ["users.read"]);
    clock.time = 130;
    assert(!slot.current(copy));
    assert(!slot.install(grant));
    grant.revision++;
    grant.verifiedAt = 130;
    assert(slot.install(grant));
    clock.time = 129;
    assert(!slot.current(copy));
    clock.time = 131;
    assert(!slot.current(copy));
    grant.revision++;
    assert(slot.install(grant));
    assert(slot.revoke(6) && !slot.current(copy) && !slot.install(grant));
    grant.revision++;
    grant.allowOffline = false;
    assert(!slot.install(grant));
    grant.revision++;
    grant.mode = Mode.online;
    assert(slot.install(grant));
    slot.invalidate();
    assert(!slot.current(copy) && !slot.install(grant));
}

// SPDX-License-Identifier: Apache-2.0
module neko.platform.iam.access;

import neko.platform.domain.enumerations.security : SecurityDomain, label, tryParseSecurityDomain;
import neko.platform.domain.enumerations.rights : AccessRight, tryParseAccessRight;
import neko.security.administrator : PolicyAdministrator;
import neko.security.domain : SecurityContext, SubjectKind, ResourceKind, tryAccessRequest;
import neko.security.policy : AccessRequest, validToken;
import neko.security.enforcement;
import neko.security.evidence : ITrustedClock, PresentedProofs;
import std.algorithm : canFind;
import std.digest.sha : sha256Of;
import std.digest : toHexString;
import std.json : J = JSONValue;
import std.exception : enforce;

@safe:

enum Mode : ubyte { unknown, online, offline }
enum Application : ubyte { unknown, platform, erp, events }

/// Bind these values in the composition root. Never accept a prebuilt binding
/// from a caller. The empty organization is a distinct ERP scope.
struct Binding {
    string tenant, domain;
    Application application;
    Mode mode;
    string organization, resource, action;

    bool valid() const {
        SecurityDomain parsed;
        if (!validToken(tenant) || !tryParseSecurityDomain(domain, parsed) ||
            domain != parsed.label || !resource.length || resource.length > 1024 ||
            organization.length > 256 || !validToken(action) ||
            (mode != Mode.online && mode != Mode.offline)) return false;
        if (application == Application.erp) return true;
        if (organization.length) return false;
        if (application == Application.events) return action == "publish";
        AccessRight right;
        return application == Application.platform && tryParseAccessRight(action, right);
    }

    /// The digest is an identifier. Authority comes from the signed-in
    /// session, live evidence and a matching policy, never from this string.
    string policyResource() const {
        enforce(valid(), "Invalid IAM binding");
        string app = application == Application.erp ? "erp" :
            application == Application.events ? "events" : "platform";
        auto encoded = J(["neko.iam.v1", tenant, domain, app,
            mode == Mode.offline ? "offline" : "online", organization, resource, action]);
        return "iam." ~ toHexString(sha256Of(encoded.toString())).idup;
    }
}

/// Read from a trusted runtime for one session. Exact scope and active
/// membership are required. No forwarding of tokens between applications.
struct Session {
    string subject, tenant, domain, device, sessionId;
    Application application;
    Mode mode;
    long verifiedAt, expiresAt;
    ulong revision;
    bool active, allowOffline;
    string[] platformRights;
}

interface SessionPort {
    /// Resolve authenticated session and revocation state atomically.
    /// Return false when the source or the offline snapshot is unavailable.
    bool current(out Session session);
}

final class AccessGate {
    private Binding binding;
    private SessionPort sessions;
    private ITrustedClock clock;
    private PolicyAdministrator policy;
    private ulong minimumRevision;
    private long highWater;
    private bool busy;

    this(Binding binding, SessionPort sessions, ITrustedClock clock,
         PolicyAdministrator policy, ulong minimumRevision) {
        enforce(binding.valid() && sessions !is null && clock !is null &&
            policy !is null && minimumRevision, "Missing IAM authority");
        this.binding = binding;
        this.sessions = sessions;
        this.clock = clock;
        this.policy = policy;
        this.minimumRevision = minimumRevision;
    }

    private bool current(const ref AccessRequest request, out Session session) {
        long now;
        if (!sessions.current(session) || !clock.tryNow(now) || now <= 0 ||
            now < highWater) return false;
        highWater = now;
        if (session.revision < minimumRevision) return false;
        minimumRevision = session.revision;
        return session.active && validToken(session.sessionId) &&
            session.subject == request.subjectId && session.device == request.deviceId &&
            session.tenant == binding.tenant && session.domain == binding.domain &&
            session.application == binding.application && session.mode == binding.mode &&
            session.verifiedAt > 0 && session.verifiedAt <= now && now < session.expiresAt &&
            (binding.mode != Mode.offline || session.allowOffline) &&
            (binding.application != Application.platform ||
                session.platformRights.canFind(binding.action));
    }

    private static final class Checked : IProtectedOperation {
        AccessGate gate;
        Session initial;
        AccessRequest request;
        IProtectedOperation operation;
        bool entered;
        bool perform(const ref SecurityContext context) {
            Session last;
            if (!gate.current(request, last) || last.sessionId != initial.sessionId ||
                last.revision != initial.revision) return false;
            entered = true;
            return operation.perform(context);
        }
    }

    /// Internal composition API. The operation must implement exactly this
    /// binding. Local business authorization remains mandatory.
    package(neko.platform.iam) EnforcementStatus run(SecurityContext context, PresentedProofs proofs,
                          IProtectedOperation operation) {
        if (busy || operation is null) return EnforcementStatus.denied;
        busy = true;
        scope(exit) busy = false;
        try {
            AccessRequest request;
            auto checked = new Checked;
            auto resource = binding.policyResource();
            auto kind = binding.application == Application.events ? SubjectKind.service : SubjectKind.human;
            if (!tryAccessRequest(context, request) || context.subject.kind != kind ||
                request.resourceId != resource || request.securityDomain != binding.domain ||
                request.action != binding.action || !current(request, checked.initial))
                return EnforcementStatus.denied;
            checked.request = request;
            checked.operation = operation;
            checked.gate = this;
            auto scope_ = OperationScope(binding.domain, resource, ResourceKind.api, binding.action);
            auto pep = new OperationEnforcementPoint(scope_, policy, checked);
            auto outcome = pep.execute(context, proofs);
            return checked.entered ? outcome : EnforcementStatus.denied;
        } catch (Exception) { return EnforcementStatus.denied; }
    }

    Binding scopeBinding() const { return binding; }
}

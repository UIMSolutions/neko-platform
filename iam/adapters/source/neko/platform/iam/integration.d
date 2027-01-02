// SPDX-License-Identifier: Apache-2.0
module neko.platform.iam.integration;
version (unittest):
import neko.platform.iam.access;
import neko.platform.iam.platform;
import neko.platform.iam.erp;
import neko.platform.iam.events;
import neko.authorization.application.ports : AuthorizationPort;
import neko.authorization.domain.model : AccessFilter;
import neko.security.administrator;
import neko.security.authorization;
import neko.security.domain;
import neko.security.enforcement;
import neko.security.evidence;
import neko.security.policy : Decision, AccessRequest;
import neko.services.events.edge.protected_publish;
import neko.services.events.edge.broker;
import neko.services.database.persistence.storages.blobs.memory : MemoryBlobStore;
import neko.services.database.persistence.storages.blobs.scoped : ScopedBlobStore;

private final class Fixture : ITrustedClock, SessionPort, IIdentityEvidenceVerifier,
                             IDeviceEvidenceVerifier, IAuthorizationEvidenceProvider {
    long time = 1100;
    Session session;
    bool available = true;
    bool revokeDuringCheck;
    bool tryNow(out long now) @safe { now = time; return available; }
    bool current(out Session result) @safe { result = session; return available; }
    bool verifyIdentity(const ref SecurityContext ctx, string proof, out SourceObservation obs) @safe {
        AccessRequest request;
        if (proof != "fixture" || !tryAccessRequest(ctx, request)) return false;
        obs = SourceObservation(request, 1000, 1300);
        return true;
    }
    bool verifyDevice(const ref SecurityContext ctx, string proof, out SourceObservation obs) @safe {
        return verifyIdentity(ctx, proof, obs);
    }
    bool resolveAuthorization(const ref SecurityContext ctx, out AuthorizationObservation obs) @safe {
        SourceObservation source;
        if (!verifyIdentity(ctx, "fixture", source)) return false;
        if (revokeDuringCheck) session.active = false;
        obs = AuthorizationObservation(source, true, [], []);
        return true;
    }
}

private final class Handler : IProtectedOperation {
    int calls;
    bool perform(const ref SecurityContext ctx) @safe { ++calls; return true; }
}

private final class ErpPort : AuthorizationPort {
    AccessFilter current;
    bool fail;
    AccessFilter filter(string token, string action) {
        if (fail) throw new Exception("Unavailable");
        return token == "local-session" ? current : AccessFilter.init;
    }
}

unittest {
    auto platform = Binding("001", "restricted", Application.platform, Mode.online,
        "", "accounts", "users.read");
    auto erp = Binding("001", "restricted", Application.erp, Mode.offline,
        "sales", "0007", "crm.customers.read");
    auto events = Binding("001", "restricted", Application.events, Mode.offline,
        "", "stock/change", "publish");
    assert(!Binding.init.valid());
    auto altered = erp;
    altered.tenant = "1";
    assert(altered.policyResource != erp.policyResource);
    altered = erp;
    altered.mode = Mode.online;
    assert(altered.policyResource != erp.policyResource);
    altered.domain = "1";
    assert(!altered.valid());

    auto source = new Fixture;
    auto collector = new EvidenceCollector(source, source, source, source);
    auto admin = new PolicyAdministrator("iam", "restricted", collector, source);
    auto topicResource = publishResource(events.tenant, events.domain, events.resource);
    auto policy = PolicySnapshot("iam", 1, "restricted", 900, 1500, [
        AuthorizationRule("platform", "alice", "", platform.policyResource, platform.action, Decision.grant, []),
        AuthorizationRule("erp", "alice", "", erp.policyResource, erp.action, Decision.grant, []),
        AuthorizationRule("events", "worker", "", events.policyResource, events.action, Decision.grant, []),
        AuthorizationRule("topic", "worker", "", topicResource, "publish", Decision.grant, [])
    ]);
    assert(admin.publish(policy) == PublicationStatus.published);
    auto domain = SecurityDomainId.fromValue("restricted");
    auto proofs = PresentedProofs("fixture", "fixture");
    SecurityContext context(Binding route, string id) {
        bool machine = route.application == Application.events;
        return SecurityContext(Subject(SubjectId.fromValue(machine ? "worker" : "alice"), domain,
            machine ? SubjectKind.service : SubjectKind.human),
            Resource(ResourceId.fromValue(route.policyResource), domain, ResourceKind.api),
            Device(DeviceId.fromValue("station"), domain), SecurityDomain(domain),
            ActionId.fromValue(route.action), RequestId.fromValue(id));
    }
    AccessGate gate(Binding route) {
        source.session = Session(route.application == Application.events ? "worker" : "alice",
            route.tenant, route.domain, "station", "s1", route.application, route.mode,
            1000, 1200, 4, true, false, []);
        return new AccessGate(route, source, source, admin, 4);
    }
    alias Status = EnforcementStatus;
    auto handler = new Handler;
    auto pages = new PlatformOperation(gate(platform), handler);
    assert(pages.execute(context(platform, "p1"), proofs) == Status.denied);
    source.session.platformRights = ["users.read"];
    assert(pages.execute(context(platform, "p1"), proofs) == Status.completed);
    assert(pages.execute(context(platform, "p1"), proofs) == Status.denied);
    source.revokeDuringCheck = true;
    assert(pages.execute(context(platform, "p2"), proofs) == Status.denied);
    assert(handler.calls == 1);
    source.revokeDuringCheck = false;

    auto local = new ErpPort;
    local.current = AccessFilter("001", erp.action, true, ["sales"]);
    local.current.actor = "alice";
    auto orders = new ErpOperation(gate(erp), local, handler);
    Status read() { return orders.execute("local-session", context(erp, "e1"), proofs); }
    assert(read() == Status.denied);
    source.session.allowOffline = true;
    source.session.tenant = "1";
    assert(read() == Status.denied);
    source.session.tenant = erp.tenant;
    source.session.revision = 3;
    assert(read() == Status.denied);
    source.session.revision = 4;
    source.session.domain = "secret";
    assert(read() == Status.denied);
    source.session.domain = erp.domain;
    source.session.mode = Mode.online;
    assert(read() == Status.denied);
    source.session.mode = Mode.offline;
    local.current.deniedIds = ["0007"];
    assert(read() == Status.denied);
    local.current.deniedIds = null;
    local.current.actor = "bob";
    assert(read() == Status.denied);
    local.current.actor = "alice";
    local.fail = true;
    assert(read() == Status.denied);
    local.fail = false;
    source.available = false;
    assert(read() == Status.denied);
    source.available = true;
    assert(read() == Status.completed && handler.calls == 2);
    assert(read() == Status.denied);

    auto store = new ScopedBlobStore(new MemoryBlobStore, "sites/001");
    auto bus = new EdgeLog(store, "restricted");
    bus.subscribe(events.resource, "audit");
    auto publisher = new ProtectedPublisher(bus, "001", "restricted", events.resource, admin, source, store);
    auto transport = new EventOperation(gate(events), publisher);
    source.session.allowOffline = true;
    auto service = context(events, "service1");
    service.resource = Resource(ResourceId.fromValue(topicResource), domain, ResourceKind.service);
    auto caller = context(events, "caller1");
    assert(transport.publish(caller, proofs, service, PresentedProofs.init, "a", "1") == Status.denied);
    assert(bus.peek(events.resource, "audit").id.length == 0);
    caller = context(events, "caller2");
    assert(transport.publish(caller, proofs, service, proofs, "a", "1") == Status.completed);
    assert(bus.peek(events.resource, "audit").id == "a");
    source.time = 1200;
    assert(transport.publish(context(events, "caller3"), proofs, service, proofs, "b", "2") == Status.denied);
}

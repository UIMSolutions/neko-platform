// SPDX-License-Identifier: Apache-2.0
module neko.platform.iam.events;

import neko.platform.iam.access;
import neko.security.domain : SecurityContext, tryAccessRequest;
import neko.security.policy : AccessRequest;
import neko.security.enforcement;
import neko.security.evidence : PresentedProofs;
import neko.services.events.edge.protected_publish : ProtectedPublisher, publishResource;
import std.exception : enforce;

@safe:

/// The service needs separate one-shot grants for IAM and the actual
/// protected topic. Neither an IAM decision nor a broker receipt is reused.
final class EventOperation {
    private AccessGate gate;
    private ProtectedPublisher publisher;

    this(AccessGate gate, ProtectedPublisher publisher) {
        enforce(gate !is null && gate.scopeBinding.application == Application.events &&
            publisher !is null, "Invalid event operation");
        this.gate = gate;
        this.publisher = publisher;
    }

    private static final class Delivery : IProtectedOperation {
        ProtectedPublisher publisher;
        SecurityContext context;
        PresentedProofs proofs;
        string id, payload;
        EnforcementStatus outcome;
        bool perform(const ref SecurityContext caller) {
            outcome = EnforcementStatus.operationFailed;
            outcome = publisher.publish(context, proofs, id, payload);
            return outcome == EnforcementStatus.completed;
        }
    }

    EnforcementStatus publish(SecurityContext caller, PresentedProofs callerProofs,
                              SecurityContext service, PresentedProofs serviceProofs,
                              string id, string payload) {
        AccessRequest a, b;
        auto route = gate.scopeBinding();
        if (!tryAccessRequest(caller, a) || !tryAccessRequest(service, b) ||
            a.subjectId != b.subjectId || a.deviceId != b.deviceId ||
            a.requestId == b.requestId || b.securityDomain != route.domain ||
            b.action != "publish" ||
            b.resourceId != publishResource(route.tenant, route.domain, route.resource))
            return EnforcementStatus.denied;
        auto delivery = new Delivery;
        delivery.publisher = publisher;
        delivery.context = service;
        delivery.proofs = serviceProofs;
        delivery.id = id;
        delivery.payload = payload;
        auto result = gate.run(caller, callerProofs, delivery);
        return result == EnforcementStatus.operationFailed ? delivery.outcome : result;
    }
}

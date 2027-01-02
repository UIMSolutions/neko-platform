// SPDX-License-Identifier: Apache-2.0
module neko.platform.iam.erp;

import neko.platform.iam.access;
import neko.authorization.application.ports : AuthorizationPort;
import neko.authorization.domain.model : Resource;
import neko.security.domain : SecurityContext, tryAccessRequest;
import neko.security.policy : AccessRequest;
import neko.security.enforcement;
import neko.security.evidence : PresentedProofs;
import std.exception : enforce;

/// ERP owns its session token, permission catalog, organization membership
/// and explicit object denials. An IAM grant cannot replace those checks.
final class ErpOperation {
    private AccessGate gate;
    private AuthorizationPort erp;
    private IProtectedOperation handler;

    this(AccessGate gate, AuthorizationPort erp, IProtectedOperation handler) {
        enforce(gate !is null && gate.scopeBinding.application == Application.erp &&
            erp !is null && handler !is null, "Invalid ERP operation");
        this.gate = gate;
        this.erp = erp;
        this.handler = handler;
    }

    EnforcementStatus execute(string localSession, SecurityContext context, PresentedProofs proofs) {
        auto route = gate.scopeBinding();
        AccessRequest request;
        if (!localSession.length || !tryAccessRequest(context, request) ||
            request.resourceId != route.policyResource || request.action != route.action ||
            request.securityDomain != route.domain) return EnforcementStatus.denied;
        try {
            auto filter = erp.filter(localSession, route.action);
            if (filter.actor != request.subjectId || filter.permission != route.action ||
                !filter.decide(Resource(route.tenant, route.organization, route.resource)).allowed)
                return EnforcementStatus.denied;
        } catch (Exception) { return EnforcementStatus.denied; }
        return gate.run(context, proofs, handler);
    }
}

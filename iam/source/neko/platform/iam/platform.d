// SPDX-License-Identifier: Apache-2.0
module neko.platform.iam.platform;

import neko.platform.iam.access;
import neko.security.domain : SecurityContext;
import neko.security.enforcement;
import neko.security.evidence : PresentedProofs;
import std.exception : enforce;

@safe:

/// One trusted handler per route. Pass rights from the current, active
/// platform account via SessionPort, never bearer claims or X-User-Id.
final class PlatformOperation {
    private AccessGate gate;
    private IProtectedOperation handler;

    this(AccessGate gate, IProtectedOperation handler) {
        enforce(gate !is null && gate.scopeBinding.application == Application.platform &&
            handler !is null, "Invalid platform operation");
        this.gate = gate;
        this.handler = handler;
    }

    EnforcementStatus execute(SecurityContext context, PresentedProofs proofs) {
        return gate.run(context, proofs, handler);
    }
}

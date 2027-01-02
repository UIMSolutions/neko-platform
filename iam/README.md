# Neko IAM integration

This opt-in DUB package provides a common enforcement point for new in-process
operations. Existing HTTP servers, login flows and session stores are unchanged.
There is no network IAM service or new credential database.

## Trusted composition

1. Resolve the active account and its tenant, domain, device, session and rights
   in an authenticated runtime. For the platform use the active account lookup
   after normal session and CSRF checks. Never derive trust from decoded claims,
   user headers, UI state or a client-selected organization.
2. Construct a Binding with the canonical platform domain label, application,
   operating mode, exact organization, resource ID and action. Preserve leading
   zeros. Register Binding.policyResource() and the exact action in a current
   Security Foundation policy for that tenant and domain. Provision separate
   policy IDs and stores per tenant. The resource digest is not a credential.
3. Inject a trusted clock, a SessionPort and a PolicyAdministrator with
   independent identity, device and authorization verifiers. Create one
   AccessGate per session and binding. Keep session, operation and state
   callbacks serialized. Use a unique request ID. Never accept caller-selected
   handlers. The session and security evidence must refer to the same authenticated
   principal and device. An upstream mapping is required if local IDs differ.
4. Only expose the fixed application wrapper. Keep the underlying operation
   private. Validate business invariants again in the transaction. An operation
   failure may follow a committed effect. Reconcile before retry.

| Wrapper | Additional checks |
| --- | --- |
| PlatformOperation | Known AccessRight and exact active account right |
| ErpOperation | Local AuthorizationPort.filter, actor, permission, tenant and Resource decision including organization and object denials |
| EventOperation | Service identity and a second independent ProtectedPublisher operation for the exact topic |

The optional adapter package imports the existing ERP model and authorization
port. Pass an IdentityAuthorization bound to the local IdentityService. Never
forward the ERP session token to another service. The event adapter requires
two distinct request IDs and separate proofs. The service subject and device
must match across both authorizations.

## Offline and revocation

Use SessionSlot only with authenticated grants from a trusted source. Set
offlineSeconds to zero to disable disconnected use. A disconnected operation
also requires an explicit offline session grant, an offline-specific policy
resource and current Security Foundation evidence. A failed clock, stale
revision or missing source cannot produce a permit. Invalidate the slot on
every connectivity transition. Reconnection requires fresh authorization.
SessionSlot is process-local. Persist the highest accepted revision and time
in trusted storage outside the cache before acknowledging updates. Restore
those floors at restart. Revoke at the current or a higher revision. An
offline node cannot observe a revocation that has not reached it.

The session is checked again inside the protected operation after grant
consumption. A change of session or revision blocks the handler and can spend
the request ID. This is intentional.

## Verification

Use sibling checkouts as pinned in ../.github/workflows/iam.yml.
The experimental Security Foundation core comes from an open draft and uses
UIM Foundation 0.3.0. The independent package avoids changing the platform root
dependency graph. Use Linux with SQLite and OpenSSL 3 development libraries.

```sh
cd neko-platform/iam
dub test --compiler=ldc2
(cd adapters && dub test --compiler=ldc2)
```

With a prepared DUB cache, add --skip-registry=all. Integration tests exercise
the platform rights catalog, the actual ERP AccessFilter with a test session
provider, and a real in-memory Event Bus and ProtectedPublisher with test
evidence. Production identities, end-user login and external brokers are
outside these tests.

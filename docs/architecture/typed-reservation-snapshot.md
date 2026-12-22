# Typed account/plan reservation snapshot

The transaction key includes the deployment security domain, resolved tenant,
global account and plan. It deliberately omits subaccount: sibling grants
consume common ancestor capacity. Versioned length-prefixed text components
preserve leading zeroes and avoid delimiter ambiguity. The key is not proof
of authorization, nor a substitute for physically separated security domains.

ReservationSnapshot uses the existing UIM Domains entity types and resolved
consumer identities, without duplicating lifecycle or quota rules. The
application validator checks the trusted scope, delegates quota reconciliation
to validateServiceInstanceQuota, rejects orphan/duplicate bindings and foreign
or duplicate consumers, and delegates each instance's complete binding subset
to validateServiceBindingSnapshot. Nonterminal bindings block instance cleanup.

This is a candidate validator, not a persistence codec or a provisioning
service. A single candidate cannot prove that omitted rows were absent, that
a transition from the previous revision is legal, or that a provider confirmed
cleanup. A future adapter must derive the key and scope server-side, decode
a complete authoritative revision with lossless typed internal serialization,
validate the transition, and commit all changes atomically via CAS. A stale
revision must be re-read, not blindly retried. Never expose internal credential
locators in public JSON or infer permissions from the catalogue.

Tests cover scope-key separation, delimiter ambiguity, quota mismatch, orphan
and duplicate bindings, duplicate consumers, and the cleanup interlock.
No live provider routes, migration or runtime wiring are introduced.

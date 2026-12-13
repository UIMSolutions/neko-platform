# Neko Sovereign Business & AI Reference Architecture

Status: accepted architectural direction, implementation pending.
Date: 2026-12-13

## Product boundaries
- Neko Platform: identity, policy, service registry, API gateway, event bus, workflow, audit, observability, tenancy and federation.
- Neko Business Applications: independently deployable domain applications, including ERP, requirements, portfolio and logistics.
- Neko Intelligence: Knowledge (ontologies and graph), Data (catalogue, products, lineage, quality), Intelligence (model gateway, retrieval and evaluation), Agents (registry, runtime and tool contracts). Governance and Federation are cross-cutting Platform capabilities.

## Normative principles
Sovereign, federated, resilient, open, secure, mission-oriented and AI-enabled by design.
Applications MUST remain functional without AI and without a remote control plane for their declared standalone use cases. Each application owns its domain logic and authoritative data. D/LDC, vibe.d, Linux containers and clean hexagonal architecture remain the default application stack. AI is an optional inbound adapter; it MUST use authorized application use cases, never bypass domain invariants or directly modify application databases.

## Integration
AIS (Application Integration Standard) shall define versioned REST/OpenAPI, OData V4 where appropriate, event contracts, identity propagation, tenant and security-domain context, idempotency, correlation and compatibility. MCP is an optional governed tool adapter, not an authorization boundary. Use transactional outbox and deduplication for reliable asynchronous integration. External SAP integration must use authorized interfaces and respect applicable contracts and API policies.

## Security and deployment
Support operator-controlled private cloud, on-premises, edge and disconnected deployments as target profiles. Preserve existing open/restricted/confidential/secret instance separation and upward-only sealed transfers. No AI, embedding, telemetry, cache, model update or federation path may bypass domain transfer policy. Do not equate these internal labels with official classification accreditation. Separate development, QA and production deployment boundaries; tenancy is not a substitute for environment isolation.

Agents require distinct identities, least privilege, scoped tools, explicit approvals for consequential writes, revocation, bounded execution, audit and fail-closed authorization. Treat retrieved content and model output as untrusted. Enforce policy at execution, not only in prompts. Model providers must be replaceable; external inference is disabled unless explicitly authorized for the data and deployment profile. Local inference must be supported. Knowledge graphs are derived, provenance-aware views, not replacements for authoritative domain records.

## Delivery sequence and acceptance gates
1. Harden Platform Core and AIS: verify token signatures or enforce a verified isolated proxy boundary; enforce tenant authorization and durable persistence. Test negative authorization and domain isolation.
2. Establish independent application deployments and contract tests; prove standalone operation.
3. Define versioned semantic identifiers, entity types, relations, provenance and classification metadata; avoid a universal shared domain model.
4. Implement Knowledge and Data as optional services; test access filtering and rebuild from authorized sources.
5. Introduce model gateway and local provider; demonstrate operation without internet and no unauthorized egress.
6. Introduce agent registry and runtime with read-only tools first, then approved writes; test prompt injection, revoked identities and audit completeness.
7. Validate disconnected federation, replay rejection, recovery and conflict handling without relaxing transfer rules.

## Scope and evidence
This is a target architecture, not a claim of implemented functionality, production readiness or Bundeswehr accreditation. Existing security-domain controls remain authoritative. Formal requirements, threat modelling, operational testing and applicable approval processes are prerequisites for sensitive deployments. SAP Business AI Platform is a strategic comparison, not a dependency or a requirement to reproduce its product portfolio.

# Neko Semantic Metamodel (NSM) v0.1

Status: accepted direction; implementation pending.
Companion: [Sovereign Business & AI](sovereign-business-ai.md).

## Principles
Each application owns its domain model and authoritative records. NSM describes published semantics, not shared persistence or inheritance. No central registry is required at runtime for standalone operation. Semantic descriptors are versioned, locally available and independently deployable.

## Concepts
- SemanticId: stable URI, independent of display name and deployment endpoint.
- ObjectType: URI, version, owning application, properties and constraints.
- ObjectReference: authority namespace, tenant, type URI and opaque object ID.
- RelationshipType: URI, source and target types, direction and cardinality.
- Relationship: typed references, provenance and classification.
- Capability: named business ability and its supporting applications.
- ProcessType: versioned business process descriptor.
- EventType: versioned business event contract.
- Provenance: source authority, record version, observation time and derivation.
- Classification: security domain and additional handling restrictions.
- Ontology: versioned set of types and relations.

## Contracts
Publish descriptors as JSON with JSON Schema validation; use URI identifiers and explicit major versions. RDF/JSON-LD projection is optional. Unknown major versions must be rejected; additive optional fields may be introduced in minor versions. Never reuse identifiers with changed meaning. References do not imply authorization.

## Example
Requirements owns Requirement; Portfolio owns Project; Product owns Product. A project defines a requirement; a product satisfies a requirement. A relation is published by its authoritative owner, with source record version and classification. Graph projections are derived and rebuildable.

## Security
Resolve tenant and authority from authenticated context. Enforce object-level access on all reads, traversals and exports. Derived records inherit applicable restrictions from their sources. Existing security-domain transfer policy is authoritative; no graph traversal or federation may bypass it. Internal domain labels are not accreditation. Avoid publishing sensitive metadata in public descriptors.

## Implementation plan
1. Add dependency-free D value types and validation under an independent semantic module.
2. Add descriptor serialization and schema compatibility tests.
3. Add local descriptor registry with version resolution.
4. Add optional REST/OData read adapters and AIS event publication.
5. Pilot Requirements and Portfolio integration using synthetic data.
6. Add optional graph projection and provenance-aware queries.

## Acceptance
Standalone operation without network; stable identifier round-trip; reject malformed descriptors, incompatible versions and invalid cardinality; tenant isolation; denied cross-domain export; idempotent projection and replay; no AI dependency.

D/LDC and vibe.d remain the application stack. Domain entities need not inherit any NSM base class.

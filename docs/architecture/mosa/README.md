# Neko MOSA Architecture Specification 0.1

Status: proposed internal architecture standard, not official Bundeswehr MOSABw accreditation or policy. This package defines technology-neutral contracts for modular business applications. Existing architecture documents remain authoritative until this proposal is accepted.

- `requirements.json`: normative catalog and acceptance criteria.
- `profiles.json`: capability profiles, separate from deployment modes.
- `schemas/component.schema.json`: structural manifest contract.
- `examples/component.json`: synthetic example, not a verified product claim.
- `ADR-001.md`: proposed adoption decision.

MUST is mandatory when applicable; SHOULD deviations require documented justification; MAY is optional. Applicability must be justified and reviewed. Missing evidence is not a pass. An exception never silently converts a failure into verified conformance. Structural validation is not behavioral validation. The registry must not be a mandatory runtime dependency. Evidence must be bound to the exact release and target environment. No official security approval is implied.

# Neko MOSA Architecture Specification 0.1

Status: proposed internal architecture standard, not official Bundeswehr MOSABw accreditation or policy. This package defines technology-neutral contracts for modular business applications. Existing architecture documents remain authoritative until this proposal is accepted.

- `requirements.json`: normative catalog and acceptance criteria.
- `profiles.json`: capability profiles, separate from deployment modes.
- `schemas/component.schema.json`: structural manifest contract.
- `schemas/evidence.schema.json`: structural evidence contract bound to release digest and environment.
- `examples/component.json` and `examples/evidence.json`: synthetic examples, not verified product claims.
- `tests/test_contracts.py`: positive and negative contract checks.
- `ADR-001.md`: proposed adoption decision.

MUST is mandatory when applicable; SHOULD deviations require documented justification; MAY is optional. Applicability must be justified and reviewed. Missing evidence is not a pass. An exception never silently converts a failure into verified conformance. Structural validation is not behavioral validation. The registry must not be a mandatory runtime dependency. Evidence must be bound to the exact release and target environment. No official security approval is implied.

Developer tooling may provide an offline structural pre-check. The versioned JSON Schema remains authoritative; passing a CLI check does not verify evidence, satisfy every requirement or establish accreditation. Contract updates should be tested against positive and negative fixtures in both repositories.

"""Structural contract tests; no product conformance is inferred."""
import copy
import json
import re
import unittest
from pathlib import Path
from jsonschema import Draft202012Validator, FormatChecker

ROOT = Path(__file__).resolve().parents[1]

def load(path):
    return json.loads((ROOT / path).read_text(encoding="utf-8"))

class Contracts(unittest.TestCase):
    def setUp(self):
        self.catalog = load("requirements.json")
        self.profiles = load("profiles.json")
        self.ids = {r["id"] for r in self.catalog["requirements"]}

    def validator(self, name):
        schema = load("schemas/" + name + ".schema.json")
        Draft202012Validator.check_schema(schema)
        return Draft202012Validator(schema, format_checker=FormatChecker())

    def test_catalog(self):
        rows = self.catalog["requirements"]
        self.assertEqual(len(rows), 58)
        self.assertEqual(len(self.ids), len(rows))
        for row in rows:
            self.assertRegex(row["id"], r"^(ARC|INT|DAT|RUN|SEC|RES|LIF)-[0-9]{3}$")
            self.assertIn(row["level"], {"MUST", "SHOULD", "MAY"})
            for field in ("statement", "acceptance", "owner"):
                self.assertTrue(row[field].strip())

    def test_profile_graph(self):
        profiles = self.profiles["profiles"]
        def visit(name, active):
            self.assertIn(name, profiles)
            self.assertNotIn(name, active)
            for parent in profiles[name]["extends"]:
                visit(parent, active | {name})
        for name in profiles:
            visit(name, set())
        schema = load("schemas/component.schema.json")
        props = schema["properties"]["spec"]["properties"]
        self.assertEqual(set(profiles), set(props["targetProfiles"]["items"]["enum"]))
        self.assertEqual(set(self.profiles["deploymentModes"]), set(props["deploymentModes"]["items"]["enum"]))

    def test_component(self):
        validator = self.validator("component")
        example = load("examples/component.json")
        validator.validate(example)
        for field in ("owner", "version", "name"):
            invalid = copy.deepcopy(example)
            del invalid["metadata"][field]
            self.assertFalse(validator.is_valid(invalid))
        for field, value in (("targetProfiles", ["unknown"]), ("deploymentModes", ["unknown"]), ("dependencies", [{}]), ("interfaces", [{}])):
            invalid = copy.deepcopy(example)
            invalid["spec"][field] = value
            self.assertFalse(validator.is_valid(invalid))

    def test_component_extended(self):
        validator = self.validator("component")
        example = load("examples/component.json")
        valid = copy.deepcopy(example)
        valid["spec"]["interfaces"] = [
            {"name": "catalog-api", "direction": "provided", "protocol": "REST",
             "contractVersion": "1", "contract": "contracts/catalog.json"}
        ]
        valid["spec"]["dependencies"] = [
            {"name": "foundation", "kind": "library", "required": True,
             "versionConstraint": "1.0"}
        ]
        validator.validate(valid)
        cases = [
            ("metadata", "name", "INVALID"),
            ("metadata", "version", "v1"),
            ("metadata", "extra", "unexpected"),
            ("spec", "targetProfiles", []),
            ("spec", "deploymentModes", ["standalone", "standalone"]),
            ("spec", "type", "invalid"),
            ("spec", "dependencies", [{"name": "foundation", "kind": "library",
                                      "required": "true", "versionConstraint": "1.0"}]),
        ]
        for section, key, value in cases:
            with self.subTest(section=section, key=key, value=value):
                invalid = copy.deepcopy(valid)
                invalid[section][key] = value
                self.assertFalse(validator.is_valid(invalid))

    def test_evidence(self):
        for name in ("date-time", "uri"):
            self.assertIn(name, FormatChecker().checkers, "Install jsonschema[format]")
        validator = self.validator("evidence")
        example = load("examples/evidence.json")
        validator.validate(example)
        self.assertIn(example["requirementId"], self.ids)
        invalid = dict(example, result="pass")
        self.assertFalse(validator.is_valid(invalid))
        valid = dict(invalid, artifacts=[{"uri": "https://example.invalid/report", "digest": example["releaseDigest"]}])
        validator.validate(valid)
        for field, value in (("releaseDigest", "wrong"), ("observedAt", "yesterday"), ("result", "unknown"), ("specificationVersion", "2.0.0")):
            self.assertFalse(validator.is_valid(dict(example, **{field: value})))

if __name__ == "__main__":
    unittest.main()

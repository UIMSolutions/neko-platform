"""Regression cases for exact stable dependency resolution."""
import copy
import unittest

from check_uim_release_graph import EXPECTED, REQUIRED, check_graph


class GraphTests(unittest.TestCase):
    def setUp(self):
        packages = [{"name": name} for name in REQUIRED["platform"]]
        for family, (release, subpackages) in EXPECTED.items():
            packages.extend({"name": name, "version": release} for name in
                            [family] + [family + ":" + s for s in subpackages.split()])
        self.graph = {"packages": packages}

    def test_exact_graph(self):
        check_graph(self.graph, "platform")

    def test_reject_drift(self):
        for name in ("uim-foundation:core", "uim-framework:oop"):
            for bad in ("0.2.0", "0.3.0-rc.1", "26.12.4-rc.1"):
                with self.subTest(name=name, version=bad):
                    graph = copy.deepcopy(self.graph)
                    next(p for p in graph["packages"] if p["name"] == name)["version"] = bad
                    with self.assertRaises(ValueError):
                        check_graph(graph, "platform")

    def test_missing_and_duplicate(self):
        for name in ("uim-domains:management", "uim-foundation:core", "uim-framework:oop"):
            with self.subTest(name=name):
                graph = copy.deepcopy(self.graph)
                graph["packages"] = [p for p in graph["packages"] if p["name"] != name]
                with self.assertRaises(ValueError):
                    check_graph(graph, "platform")
        self.graph["packages"].append(self.graph["packages"][0])
        with self.assertRaises(ValueError):
            check_graph(self.graph, "platform")

    def test_bim_subset(self):
        graph = {"packages": [
            {"name": "uim-domains:bim"},
            {"name": "uim-foundation:core", "version": "0.3.0"},
            {"name": "uim-foundation:types", "version": "0.3.0"},
        ]}
        check_graph(graph, "bim")
        graph["packages"][1]["version"] = "0.2.0"
        with self.assertRaises(ValueError):
            check_graph(graph, "bim")


if __name__ == "__main__":
    unittest.main()

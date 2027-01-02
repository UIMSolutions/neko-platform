"""Verify the resolved stable UIM graph without accepting RCs or duplicates."""
import json
import sys

EXPECTED = {
    "uim-foundation": ("0.3.0", "core collections reflection types errors oop json xml yaml ini i18n emf numerics strings testing plist"),
    "uim-framework": ("26.12.4", "core oop errors emf jsons service xml ui5 web yaml i18n"),
}
REQUIRED = {
    "platform": {"uim-domains:management", "uim-domains:domain", "uim-domains:common"},
    "aggregate": {"uim-domains:management", "uim-foundation:core", "uim-framework:oop"},
    "management": {"uim-domains:management", "uim-foundation:core", "uim-framework:oop"},
    "bim": {"uim-domains:bim", "uim-foundation:core", "uim-foundation:types"},
}


def check_graph(graph, mode):
    packages = [p for p in graph["packages"] if p["name"].split(":")[0] in
                (*EXPECTED, "uim-domains")]
    names = {p["name"] for p in packages}
    if len(names) != len(packages) or not REQUIRED[mode] <= names:
        raise ValueError(f"{mode}: duplicate or missing UIM dependencies")
    for family, (release, subpackages) in EXPECTED.items():
        required = {family} | {family + ":" + name for name in subpackages.split()}
        entries = [p for p in packages if p["name"].split(":")[0] == family]
        actual = {p["name"] for p in entries}
        if not actual <= required or (mode == "platform" and actual != required):
            raise ValueError(f"{mode}: unexpected or incomplete {family} graph")
        if any(p.get("version") != release for p in entries):
            raise ValueError(f"{mode}: expected {family} {release}")


if __name__ == "__main__":
    with open(sys.argv[2]) as source:
        check_graph(json.load(source), sys.argv[1])
    print(f"Verified stable UIM graph: {sys.argv[1]}")

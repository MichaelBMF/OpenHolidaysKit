"""Check the draft 2020-12 schema and semantic invariants used by the evaluator."""
from datetime import date
import json
from pathlib import Path

from jsonschema import Draft202012Validator, ValidationError

root = Path(__file__).resolve().parents[2]
core = root / "data/core"
fixtures = root / "tests/fixtures"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


validator = Draft202012Validator(read(root / "data/schema/holidays.schema.json"))


def require(condition, context):
    if not condition:
        raise ValueError(context)


def check_rule(rule):
    expr = rule["date"]
    kind = expr["kind"]
    if kind in ("fixed", "weekdayRelative"):
        anchor = date(2000, expr["month"], expr["day"])
        if kind == "weekdayRelative":
            edge = date(2000, 1, 1) if expr["direction"] == "before" else date(2000, 12, 31)
            require(abs((anchor - edge).days) >= 7 * expr["nth"], rule)
    elif kind == "oneOff":
        date.fromisoformat(expr["date"])
    elif kind == "dateList":
        dates = [date.fromisoformat(value) for value in expr["dates"]]
        require(dates == sorted(set(dates)) and "shift" not in rule, rule)
    days = [d for case in rule.get("shift", {}).get("cases", []) for d in case["on"]]
    require(len(days) == len(set(days)), rule)
    for interval in rule.get("active", []):
        if "from" in interval and "to" in interval:
            require(interval["from"] <= interval["to"], rule)


def check_level(level, inherited, seen):
    code = level["code"]
    require(code not in seen, f"Duplicate profile {code}")
    seen.add(code)
    rules = level.get("rules", [])
    require(len({r["id"] for r in rules}) == len(rules), f"Duplicate ID in {code}")
    current = set(inherited)
    for rule in rules:
        if rule.get("removed"):
            require(rule["id"] in inherited, f"Invalid removal in {code}: {rule}")
            current.remove(rule["id"])
        else:
            current.add(rule["id"])
            check_rule(rule)
    children = level.get("subdivisions", [])
    require(sum(child.get("isDefault", False) for child in children) <= 1, code)
    for child in children:
        require(child["code"].startswith(code + "-"), child["code"])
        check_level(child, current, seen)


def validate(paths):
    versions, seen = set(), set()
    for path in paths:
        data = read(path)
        validator.validate(data)
        versions.add(data["dataVersion"])
        country = data["country"]
        if path.parent == core:
            require(country["code"] == path.stem, path)
        require(1 <= country["years"]["from"] <= country["years"]["to"] <= 9999, path)
        check_level(country, set(), seen)
    require(len(versions) == 1, versions)


countries = set(read(Path("countries.json")))
require(countries == {p.stem for p in core.glob("*.json")}, "Unexpected or missing country file")
require(countries | {"ZZ"} == {p.parent.name for p in (root / "tests/golden").glob("*/*.json")},
        "Unexpected or missing golden directory")
validate(sorted(core.glob("*.json")))
validate(sorted((fixtures / "valid").glob("*.json")))
invalid = fixtures / "invalid"
cases = read(invalid / "expected.json")["cases"]
for case in cases:
    try:
        validate([invalid / name for name in case["files"]])
    except (ValueError, ValidationError):
        continue
    raise ValueError(f"Accepted invalid fixture {case}")
print(f"Validated {len(countries)} core files and valid fixtures, rejected {len(cases)} invalid cases")

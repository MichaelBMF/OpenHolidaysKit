#!/usr/bin/env python3
"""Generate golden files from country data.

This is an independent reference evaluator of specs/rule-language.md, written in Python so that
neither the Swift nor the Kotlin engine becomes the reference for the other. It uses the standard
library only.

Usage:
    tools/generate-fixtures/generate.py <data-file.json>... --out tests/golden [--from 2010 --to 2040]

For every country and subdivision code in the given files it writes
<out>/<COUNTRY>/<PROFILE>.json in the format of specs/test-and-parity.md.
"""

import argparse
import datetime
import json
import os
import sys

ALL_TYPES = ["bank", "observance", "optional", "public", "school"]
WEEKDAYS = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]


def easter_sunday(year):
    """Anonymous Gregorian algorithm (Meeus/Jones/Butcher)."""
    a = year % 19
    b, c = divmod(year, 100)
    d, e = divmod(b, 4)
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i, k = divmod(c, 4)
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l) // 451
    month, day = divmod(h + l - 7 * m + 114, 31)
    return datetime.date(year, month, day + 1)


def orthodox_easter_sunday(year):
    """Meeus' Julian algorithm, converted to the Gregorian calendar."""
    a, b, c = year % 4, year % 7, year % 19
    d = (19 * c + 15) % 30
    e = (2 * a + 4 * b - d + 34) % 7
    month, day = divmod(d + e + 114, 31)
    julian = datetime.date(year, month, day + 1)
    return julian + datetime.timedelta(days=year // 100 - year // 400 - 2)


def make_date(year, month, day):
    try:
        return datetime.date(year, month, day)
    except ValueError:
        return None


def evaluate(expr, year):
    kind = expr["kind"]
    if kind == "fixed":
        return make_date(year, expr["month"], expr["day"])
    if kind == "easter":
        return easter_sunday(year) + datetime.timedelta(days=expr["offset"])
    if kind == "orthodoxEaster":
        return orthodox_easter_sunday(year) + datetime.timedelta(days=expr["offset"])
    if kind == "oneOff":
        date = datetime.date.fromisoformat(expr["date"])
        return date if date.year == year else None
    if kind == "weekdayRelative":
        anchor = make_date(year, expr["month"], expr["day"])
        if anchor is None:
            return None
        target = WEEKDAYS.index(expr["weekday"])
        step = -1 if expr["direction"] == "before" else 1
        current, found = anchor, 0
        while True:
            current += datetime.timedelta(days=step)
            if current.weekday() == target:
                found += 1
                if found == expr["nth"]:
                    return current
    if kind == "nthWeekdayInMonth":
        target = WEEKDAYS.index(expr["weekday"])
        month = expr["month"]
        days = [make_date(year, month, d) for d in range(1, 32)]
        matches = [d for d in days if d is not None and d.weekday() == target]
        nth = expr["nth"]
        if nth == -1:
            return matches[-1]
        return matches[nth - 1] if nth <= len(matches) else None
    raise ValueError(f"unknown kind {kind}")


def apply_shift(rule, date):
    shift = rule.get("shift")
    if shift is None or date is None:
        return date
    weekday = WEEKDAYS[date.weekday()]
    for case in shift["cases"]:
        if weekday in case["on"]:
            step = 1 if case["direction"] == "next" else -1
            target = WEEKDAYS.index(case["weekday"])
            current = date + datetime.timedelta(days=step)
            while current.weekday() != target:
                current += datetime.timedelta(days=step)
            return current
    return None if shift.get("substituteOnly", False) else date


def is_active(rule, year):
    intervals = rule.get("active")
    if intervals is None:
        return True
    return any(iv.get("from", year) <= year <= iv.get("to", year) for iv in intervals)


def profiles(country):
    """Yield (code, rule set) for the country and every subdivision, depth-first in data order."""
    def merged(base, rules):
        result = dict(base)
        for rule in rules:
            if rule.get("removed"):
                del result[rule["id"]]
            else:
                result[rule["id"]] = rule
        return result

    root = merged({}, country["rules"])
    yield country["code"], root

    def walk(subdivisions, inherited):
        for sub in subdivisions:
            own = merged(inherited, sub.get("rules", []))
            yield sub["code"], own
            yield from walk(sub.get("subdivisions", []), own)

    yield from walk(country.get("subdivisions", []), root)


def holidays(rules, year):
    """Evaluate every rule for the previous, the requested and the next year; keep dates in year."""
    result = []
    for rule in rules.values():
        for rule_year in (year - 1, year, year + 1):
            if not is_active(rule, rule_year):
                continue
            if rule["date"]["kind"] == "dateList":
                dates = [datetime.date.fromisoformat(d) for d in rule["date"]["dates"]]
                dates = [d for d in dates if d.year == rule_year]
            else:
                dates = [apply_shift(rule, evaluate(rule["date"], rule_year))]
            for date in dates:
                if date is None or date.year != year:
                    continue
                result.append((date.isoformat(), rule["id"], rule["type"], rule["names"]))
    result.sort(key=lambda h: (h[0], h[1].encode("utf-8")))
    return result


def write_golden(path, golden):
    """One line per year keeps diffs readable and files small."""
    lines = ["{"]
    for key in ("profile", "dataVersion", "types"):
        lines.append(f"  {json.dumps(key)}: {json.dumps(golden[key], ensure_ascii=False)},")
    lines.append('  "names": {')
    names = list(golden["names"].items())
    for index, (rule_id, translations) in enumerate(names):
        comma = "," if index < len(names) - 1 else ""
        lines.append(f"    {json.dumps(rule_id)}: {json.dumps(translations, ensure_ascii=False)}{comma}")
    lines.append("  },")
    lines.append('  "years": {')
    years = list(golden["years"].items())
    for index, (year, entries) in enumerate(years):
        comma = "," if index < len(years) - 1 else ""
        lines.append(f"    {json.dumps(year)}: {json.dumps(entries, ensure_ascii=False)}{comma}")
    lines.append("  }")
    lines.append("}")
    with open(path, "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines) + "\n")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("files", nargs="+")
    parser.add_argument("--out", required=True)
    parser.add_argument("--from", dest="first", type=int, default=2010)
    parser.add_argument("--to", dest="last", type=int, default=2040)
    args = parser.parse_args()

    for path in args.files:
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
        country = data["country"]
        supported = range(country["years"]["from"], country["years"]["to"] + 1)
        out_dir = os.path.join(args.out, country["code"])
        os.makedirs(out_dir, exist_ok=True)
        for code, rules in profiles(country):
            names, years = {}, {}
            for year in range(args.first, args.last + 1):
                if year not in supported:
                    continue
                entries = holidays(rules, year)
                for _, rule_id, _, rule_names in entries:
                    names[rule_id] = dict(sorted(rule_names.items()))
                years[str(year)] = [[date, rule_id, kind] for date, rule_id, kind, _ in entries]
            golden = {
                "profile": code,
                "dataVersion": data["dataVersion"],
                "types": ALL_TYPES,
                "names": dict(sorted(names.items())),
                "years": years,
            }
            write_golden(os.path.join(out_dir, f"{code}.json"), golden)
    return 0


if __name__ == "__main__":
    sys.exit(main())

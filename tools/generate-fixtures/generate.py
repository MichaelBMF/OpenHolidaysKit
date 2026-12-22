#!/usr/bin/env python3
"""Generate golden files from country data.

This is an independent reference evaluator of specs/rule-language.md, written in Python so that
neither the Swift nor the Kotlin engine becomes the reference for the other. It uses the standard
library only.

Usage:
    tools/generate-fixtures/generate.py <data-file.json>... --out tests/golden [--from 2000 --to 2040]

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
    result = []
    for rule in rules.values():
        if not is_active(rule, year):
            continue
        date = evaluate(rule["date"], year)
        if date is None:
            continue
        assert date.year == year, (rule["id"], year)
        result.append({
            "date": date.isoformat(),
            "id": rule["id"],
            "type": rule["type"],
            "names": dict(sorted(rule["names"].items())),
        })
    result.sort(key=lambda h: (h["date"], h["id"].encode("utf-8")))
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("files", nargs="+")
    parser.add_argument("--out", required=True)
    parser.add_argument("--from", dest="first", type=int, default=2000)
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
            years = {
                str(year): holidays(rules, year)
                for year in range(args.first, args.last + 1)
                if year in supported
            }
            golden = {
                "profile": code,
                "dataVersion": data["dataVersion"],
                "types": ALL_TYPES,
                "years": years,
            }
            with open(os.path.join(out_dir, f"{code}.json"), "w", encoding="utf-8") as handle:
                json.dump(golden, handle, ensure_ascii=False, indent=1)
                handle.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())

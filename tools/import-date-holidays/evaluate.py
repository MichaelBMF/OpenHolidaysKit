"""Evaluate proposed expressions with the same independent evaluator used for goldens."""
import json
from pathlib import Path
import runpy
import sys

generator = runpy.run_path(str(Path(__file__).resolve().parents[1] / "generate-fixtures/generate.py"))
rules = {str(i): dict(rule, id=str(i), names={}) for i, rule in enumerate(json.load(sys.stdin))}
dates = [[] for _ in rules]
for year in range(2000, 2100):
    for date, rule_id, _, _ in generator["holidays"](rules, year):
        dates[int(rule_id)].append(date)
json.dump(dates, sys.stdout)

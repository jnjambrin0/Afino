#!/usr/bin/env python3
"""Unblind completed prompt-eval answer reviews offline. Refuse missing scores."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path


def summarize(directory):
    def load(name):
        rows = json.loads((directory / name).read_text())
        result = {row["number"]: row for row in rows}
        if len(rows) != len(result):
            raise ValueError(f"Duplicate row in {name}")
        return result

    key, blind, pairs = map(load, ["key.json", "blind.json", "pairs.json"])
    if not key or set(key) != set(blind) or set(key) != set(pairs):
        raise ValueError("Incomplete trial. Do not rank it.")
    totals = defaultdict(Counter)
    issues = []
    for number, trial in key.items():
        row, pair = blind[number], pairs[number]
        order = trial["order"]
        if not trial["comparable"] or sorted(order) != ["candidate", "original", "reference"]:
            raise ValueError(f"Mixed respondent or invalid order at {number}")
        if any(len(row[field]) != 3 for field in ("scores", "omissions", "inventions", "answers")):
            raise ValueError(f"Invalid review at {number}")
        if any(type(s) is not int or not 1 <= s <= 5 for s in row["scores"]):
            raise ValueError(f"Score each answer from 1 to 5 at {number}")
        scores = dict(zip(order, row["scores"]))
        stats = totals[trial["config"]]
        stats["n"] += 1
        stats["target/" + pair["target"]] += 1
        for other in ("original", "reference"):
            diff = scores["candidate"] - scores[other]
            stats[other + ("/win" if diff > 0 else "/loss" if diff < 0 else "/tie")] += 1
        for i, origin in enumerate(order):
            stats[origin + "/points"] += scores[origin]
            for field in ("omissions", "inventions"):
                if row[field][i].strip():
                    stats[origin + "/" + field] += 1
                    issues.append([number, pair["fixture"], origin, field, row[field][i]])
    for stats in totals.values():
        for origin in ("original", "reference", "candidate"):
            stats[origin + "/mean"] = stats.pop(origin + "/points") / stats["n"]
    return {"byProfile": totals, "reviewIndividually": issues}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    print(json.dumps(summarize(parser.parse_args().directory), indent=2, ensure_ascii=False))

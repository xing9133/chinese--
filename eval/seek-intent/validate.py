#!/usr/bin/env python3
"""Validate the RC14 natural-language seek-intent regression set."""
import json
from collections import Counter
from pathlib import Path

path = Path(__file__).with_name("queries.jsonl")
rows = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]
assert len(rows) == 100, f"expected 100 cases, got {len(rows)}"
assert len({row["id"] for row in rows}) == len(rows), "duplicate case id"
counts = Counter(row["category"] for row in rows)
assert len(counts) == 10 and set(counts.values()) == {10}, counts
allowed_modes = {"resonance", "comfort", "encouragement"}
for row in rows:
    assert row["mode"] in allowed_modes, row["id"]
    assert isinstance(row["query"], str) and row["query"].strip(), row["id"]
    assert isinstance(row["expected_direction"], list) and row["expected_direction"], row["id"]
    assert isinstance(row["avoid"], list) and row["avoid"], row["id"]
print(f"Validated {len(rows)} cases across {len(counts)} categories.")

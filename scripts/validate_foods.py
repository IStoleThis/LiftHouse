#!/usr/bin/env python3
"""Sanity-check Sources/LiftHouseCore/Resources/foods.json.

Run from the repo root:  python3 scripts/validate_foods.py
Prints per-serving calories, protein and cost for every recipe and fails
on unknown ingredient ids, missing fields or implausible numbers.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "Sources" / "LiftHouseCore" / "Resources" / "foods.json"

VALID_UNITS = {"g", "ml", "piece", "tsp"}
VALID_AISLES = {"produce", "meat", "dairy", "bakery", "pantry", "frozen", "staples"}
VALID_SLOTS = {"breakfast", "lunch", "dinner", "snack"}
VALID_GOALS = {"cut", "maintain", "bulk"}


def main() -> int:
    data = json.loads(DATA.read_text())
    errors = []
    ingredients = {}
    for ing in data["ingredients"]:
        iid = ing["id"]
        if iid in ingredients:
            errors.append(f"duplicate ingredient id {iid}")
        ingredients[iid] = ing
        for key in ("name", "aisle", "unit", "per", "kcal", "p", "c", "f", "packSize", "packLabel", "price"):
            if key not in ing:
                errors.append(f"{iid}: missing {key}")
        if ing.get("unit") not in VALID_UNITS:
            errors.append(f"{iid}: bad unit {ing.get('unit')}")
        if ing.get("aisle") not in VALID_AISLES:
            errors.append(f"{iid}: bad aisle {ing.get('aisle')}")
        if ing.get("unit") == "piece" and not (ing.get("single") and ing.get("plural")):
            errors.append(f"{iid}: piece units need single/plural names")
        # Atwater check: 4/4/9 should land near the stated kcal (fiber and rounding allowed).
        atwater = 4 * ing["p"] + 4 * ing["c"] + 9 * ing["f"]
        if ing["kcal"] > 100 and abs(atwater - ing["kcal"]) / ing["kcal"] > 0.15:
            errors.append(f"{iid}: kcal {ing['kcal']} vs 4/4/9 estimate {atwater:.0f}")

    recipe_ids = set()
    print(f"{'recipe':42} {'slots':18} {'kcal':>5} {'P':>5} {'C':>5} {'F':>5} {'P/100kcal':>9} {'$/srv':>6}")
    for r in data["recipes"]:
        rid = r["id"]
        if rid in recipe_ids:
            errors.append(f"duplicate recipe id {rid}")
        recipe_ids.add(rid)
        if not set(r["slots"]) <= VALID_SLOTS:
            errors.append(f"{rid}: bad slots {r['slots']}")
        if not set(r["goals"]) <= VALID_GOALS or not r["goals"]:
            errors.append(f"{rid}: bad goals {r['goals']}")
        if not r.get("steps"):
            errors.append(f"{rid}: no steps")
        kcal = p = c = f = cost = 0.0
        for item in r["items"]:
            ing = ingredients.get(item["id"])
            if ing is None:
                errors.append(f"{rid}: unknown ingredient {item['id']}")
                continue
            factor = item["qty"] / ing["per"]
            kcal += ing["kcal"] * factor
            p += ing["p"] * factor
            c += ing["c"] * factor
            f += ing["f"] * factor
            cost += ing["price"] / ing["packSize"] * item["qty"]
        if not 100 <= kcal <= 900:
            errors.append(f"{rid}: {kcal:.0f} kcal per serving looks wrong")
        print(f"{r['name'][:42]:42} {','.join(r['slots']):18} {kcal:5.0f} {p:5.1f} {c:5.1f} {f:5.1f} {p * 100 / kcal:9.1f} {cost:6.2f}")

    if errors:
        print("\nERRORS:")
        for e in errors:
            print("  -", e)
        return 1
    print(f"\nOK: {len(ingredients)} ingredients, {len(recipe_ids)} recipes")
    return 0


if __name__ == "__main__":
    sys.exit(main())

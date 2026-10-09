#!/usr/bin/env python3
"""Draft the daily pool (sorties/daily.txt): deterministic candidates across
every era and goal. Drafting is cheap; the gate is build_sorties.py (rules)
and then probe_sorties.lua daily (winnable through the real tick), and
screen_daily.py keeps only the candidates the probe cleared.

    python3 gen_daily.py 60 && python3 build_sorties.py &&
    lua probe_sorties.lua daily 5 2> daily.tsv; python3 screen_daily.py daily.tsv &&
    lua probe_sorties.lua daily 5 2> daily.tsv; python3 set_pars.py daily daily.tsv && python3 build_sorties.py
"""
import random
import sys

ERAS = [1910, 1940, 1970, 1982, 2001]
ADJ = ["Morning", "Noon", "Evening", "Night", "Storm", "Clear", "Iron", "Paper", "Silver", "Thunder", "Quiet",
       "Long", "Short", "High", "Low", "Cold", "Bright", "Grey", "Last", "First"]
NOUN = ["Run", "Watch", "Patrol", "Sweep", "Climb", "Dive", "Front", "Line", "Circle", "Gap", "Ceiling", "Drift",
        "Crossing", "Tide", "Hour", "Pass", "Lane", "Field", "Sky", "Wind"]


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 60
    rng = random.Random(2026)
    names, rows = set(), []
    while len(rows) < n:
        era = ERAS[len(rows) % 5]
        goal = rng.choice(["kills", "kills", "rescue", "formations", "flagship", "survive"])
        name = f"{rng.choice(ADJ)} {rng.choice(NOUN)}"
        if name in names:
            continue
        names.add(name)
        cap = rng.randint(5, 9)
        lives = 3 if goal in ("rescue", "survive") or era <= 1940 else rng.choice([2, 3])
        script = [f"cap={cap}"]
        if goal == "kills":
            k, time = rng.randint(16, 36), 0
            time = int(k * 3.5) + 20
        elif goal == "rescue":
            k, time = rng.randint(2, 5), 150
            script.append(f"paras={k}")
        elif goal == "formations":
            k, time = rng.randint(1, 3), 120
        elif goal == "flagship":
            k, time = rng.randint(12, 36), 200
        else:
            k = rng.choice([45, 60, 75])
            time = k
        rows.append(f"{len(rows) + 1:<3}| {name:<17} | {era} | {goal:<10} | {k:<2} | {time:<3} | {lives} | {time if time else 120:<3} | {' '.join(script)}")
    head = ["# The daily pool: drafted by gen_daily.py, gated by build_sorties.py, screened by",
            "# probe_sorties.lua daily (screen_daily.py), pars by set_pars.py. Do not hand-edit pars.",
            "# index | name | era | goal | n | time | lives | par | script"]
    open("sorties/daily.txt", "w").write("\n".join(head + rows) + "\n")
    print(f"drafted {len(rows)} daily candidates")


if __name__ == "__main__":
    main()

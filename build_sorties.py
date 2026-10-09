#!/usr/bin/env python3
"""Compile sorties/sorties.txt and sorties/daily.txt into source/sorties.lua.

    python3 build_sorties.py          # exits non-zero, naming the rule, on any rejection

The compiler's job is to REJECT (SKILL.md section 6). Rules:

  R1  every line has the 9 fields; numbers are numbers
  R2  the era is one of the five years; the goal is a known kind
  R3  indices run 1..N with no gap (per file)
  R4  names are unique across both files, and use no banned word
  R5  lives are 1..3
  R6  the goal size is sane: kills 8..60, rescue 1..5 (and paras >= n),
      formations 1..4, flagship 0..KILLS_PER_STAGE, survive 20..120 (= time)
  R7  the par is winnable: par <= time (when timed), and par >= the floor a
      perfect player needs (kills / MAX_KILL_RATE, survive = n)
  R8  Sorties run in era order, and within an era the pressure never falls
      (pressure = era rank + cap/4 + missiles + goal rate - lives/2)
  R9  the copied constants agree with source/constants.lua
      (test_build_sorties.py runs the Lua to prove it)
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ERAS = [1910, 1940, 1970, 1982, 2001]
GOALS = ("kills", "rescue", "formations", "flagship", "survive")
TOKENS = ("cap", "paras", "missiles", "nomissiles", "noformations", "nofighters")
BANNED = ("time pilot", "timepilot", "konami", "centuri", "mother", "b-52", "b-25", "ch-47")
# copied from source/constants.lua (R9)
KILLS_PER_STAGE = 56
MAX_FIGHTERS = 7
MAX_KILL_RATE = 0.9          # TUNING: kills per second a perfect player can sustain


class Reject(Exception):
    pass


def parse_script(tok, where):
    out = {}
    if tok.strip() in ("", "-"):
        return out
    for t in tok.split():
        k, _, v = t.partition("=")
        if k not in TOKENS:
            raise Reject(f"R1 {where}: unknown script token {t!r}")
        if v:
            if not v.isdigit():
                raise Reject(f"R1 {where}: {k} needs a number")
            out[k] = int(v)
        else:
            out[k] = True
    return out


def parse(path):
    rows = []
    for ln, line in enumerate(open(path), 1):
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        f = [x.strip() for x in line.split("|")]
        where = f"{os.path.basename(path)}:{ln}"
        if len(f) != 9:
            raise Reject(f"R1 {where}: {len(f)} fields, want 9")
        idx, name, era, goal, n, time, lives, par, script = f
        for label, v in (("index", idx), ("era", era), ("n", n), ("time", time), ("lives", lives), ("par", par)):
            if not re.fullmatch(r"\d+", v):
                raise Reject(f"R1 {where}: {label} {v!r} is not a number")
        rows.append(dict(where=where, index=int(idx), name=name, era=int(era), goal=goal, n=int(n),
                         time=int(time), lives=int(lives), par=int(par), script=parse_script(script, where)))
    return rows


def pressure(r):
    s = r["script"]
    cap = s.get("cap", MAX_FIGHTERS)
    missiles = 1 if (s.get("missiles") or (r["era"] in (1970, 1982) and not s.get("nomissiles"))) else 0
    rate = {"kills": r["n"] / max(1, r["time"] or 120), "flagship": (r["n"] + 20) / max(1, r["time"] or 160),
            "rescue": r["n"] / 5, "formations": r["n"] / 3, "survive": r["n"] / 60}[r["goal"]]
    return ERAS.index(r["era"]) + cap / 4 + missiles + rate - r["lives"] / 2


def validate(rows, ordered, seen_names):
    for i, r in enumerate(rows, 1):
        w = r["where"]
        if r["era"] not in ERAS:
            raise Reject(f"R2 {w}: era {r['era']} is not one of {ERAS}")
        if r["goal"] not in GOALS:
            raise Reject(f"R2 {w}: goal {r['goal']!r} unknown")
        if r["index"] != i:
            raise Reject(f"R3 {w}: index {r['index']}, want {i}")
        low = r["name"].lower()
        if r["name"] in seen_names:
            raise Reject(f"R4 {w}: duplicate name {r['name']!r}")
        if any(b in low for b in BANNED):
            raise Reject(f"R4 {w}: banned word in {r['name']!r}")
        seen_names.add(r["name"])
        if not 1 <= r["lives"] <= 3:
            raise Reject(f"R5 {w}: lives {r['lives']} outside 1..3")
        g, n, s = r["goal"], r["n"], r["script"]
        bounds = {"kills": (8, 60), "rescue": (1, 5), "formations": (1, 4), "flagship": (0, KILLS_PER_STAGE),
                  "survive": (20, 120)}[g]
        if not bounds[0] <= n <= bounds[1]:
            raise Reject(f"R6 {w}: {g} n={n} outside {bounds}")
        if g == "rescue" and s.get("paras", 0) < n:
            raise Reject(f"R6 {w}: rescue {n} needs paras>={n}")
        if g == "formations" and s.get("noformations"):
            raise Reject(f"R6 {w}: a formations goal with noformations")
        if g == "survive" and r["time"] != n:
            raise Reject(f"R6 {w}: survive {n} wants time {n}")
        if r["time"] and r["par"] > r["time"]:
            raise Reject(f"R7 {w}: par {r['par']} > time {r['time']}")
        floor = {"kills": n / MAX_KILL_RATE, "flagship": (n + 7) / MAX_KILL_RATE, "survive": n,
                 "rescue": 10 * n, "formations": 12 * n}[g]
        if r["par"] < floor:
            raise Reject(f"R7 {w}: par {r['par']} is under the winnable floor {floor:.0f}")
    if ordered:
        for a, b in zip(rows, rows[1:]):
            if b["era"] < a["era"]:
                raise Reject(f"R8 {b['where']}: era {b['era']} after {a['era']}")
            if b["era"] == a["era"] and pressure(b) < pressure(a) - 1e-9:
                raise Reject(f"R8 {b['where']}: pressure {pressure(b):.2f} falls below {pressure(a):.2f}")


def lua_row(r):
    s = r["script"]
    parts = [f'index = {r["index"]}', f'name = "{r["name"]}"', f'era = {ERAS.index(r["era"]) + 1}',
             f'goal = "{r["goal"]}"', f'n = {r["n"]}', f'time = {r["time"]}', f'lives = {r["lives"]}',
             f'par = {r["par"]}']
    sc = []
    if "cap" in s: sc.append(f'cap = {s["cap"]}')
    if "paras" in s: sc.append(f'paras = {s["paras"]}')
    if s.get("missiles"): sc.append("missiles = true")
    if s.get("nomissiles"): sc.append("missiles = false")
    if s.get("noformations"): sc.append("formations = false")
    if s.get("nofighters"): sc.append("fighters = false")
    parts.append("script = { " + ", ".join(sc) + " }")
    return "    { " + ", ".join(parts) + " },"


def build(src_dir=None, out=None):
    src_dir = src_dir or os.path.join(HERE, "sorties")
    names = set()
    main = parse(os.path.join(src_dir, "sorties.txt"))
    validate(main, True, names)
    daily_path = os.path.join(src_dir, "daily.txt")
    daily = parse(daily_path) if os.path.exists(daily_path) else []
    validate(daily, False, names)
    lines = ["-- Generated by build_sorties.py from sorties/sorties.txt and sorties/daily.txt. NEVER EDIT.",
             "Sorties = {", "  list = {"] + [lua_row(r) for r in main] + ["  },", "  daily = {"] + \
        [lua_row(r) for r in daily] + ["  },", "}", ""]
    out = out or os.path.join(HERE, "source", "sorties.lua")
    with open(out, "w") as fh:
        fh.write("\n".join(lines))
    return main, daily


def main():
    try:
        main_rows, daily = build()
    except Reject as e:
        print("REJECTED:", e)
        return 1
    print(f"built source/sorties.lua: {len(main_rows)} sorties, {len(daily)} daily")
    return 0


if __name__ == "__main__":
    sys.exit(main())

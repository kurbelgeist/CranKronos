#!/usr/bin/env python3
"""The compiler's own tests: the interesting cases are the rejections
(SKILL.md 6). Each rule gets a board that must be refused, by name.

    python3 test_build_sorties.py
"""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_sorties as B  # noqa: E402

GOOD = """1 | Alpha | 1910 | kills | 20 | 90 | 3 | 40 | cap=6
2 | Bravo | 1910 | flagship | 16 | 150 | 3 | 35 | cap=8
3 | Charlie | 1940 | formations | 2 | 120 | 3 | 30 | cap=5
"""
passed = failed = 0


def check(label, cond):
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
        print("FAIL", label)


def build_with(sorties, daily=""):
    d = tempfile.mkdtemp()
    try:
        open(os.path.join(d, "sorties.txt"), "w").write(sorties)
        if daily:
            open(os.path.join(d, "daily.txt"), "w").write(daily)
        B.build(d, os.path.join(d, "out.lua"))
        return None
    except B.Reject as e:
        return str(e)
    finally:
        shutil.rmtree(d)


def rejects(label, sorties, rule, daily=""):
    msg = build_with(sorties, daily)
    check(f"{label} -> {rule} (got {msg})", msg is not None and msg.startswith(rule))


check("a good file builds", build_with(GOOD) is None)
rejects("8 fields", "1 | A | 1910 | kills | 20 | 90 | 3 | 40\n", "R1")
rejects("a word for a number", "1 | A | 1910 | kills | lots | 90 | 3 | 40 | -\n", "R1")
rejects("an unknown script token", "1 | A | 1910 | kills | 20 | 90 | 3 | 40 | turbo\n", "R1")
rejects("an unknown era", "1 | A | 1955 | kills | 20 | 90 | 3 | 40 | -\n", "R2")
rejects("an unknown goal", "1 | A | 1910 | loops | 20 | 90 | 3 | 40 | -\n", "R2")
rejects("an index gap", GOOD.replace("3 | Charlie", "4 | Charlie"), "R3")
rejects("a duplicate name", GOOD.replace("Charlie", "Alpha"), "R4")
rejects("a name used in the daily too", GOOD, "R4", daily="1 | Alpha | 1970 | kills | 20 | 90 | 3 | 40 | -\n")
rejects("a banned word", GOOD.replace("Charlie", "The Mother Ship"), "R4")
rejects("zero lives", GOOD.replace("| 3 | 40 |", "| 0 | 40 |"), "R5")
rejects("four lives", GOOD.replace("| 3 | 40 |", "| 4 | 40 |"), "R5")
rejects("a kills goal of 3", "1 | A | 1910 | kills | 3 | 90 | 3 | 40 | -\n", "R6")
rejects("a rescue without the parachutists", "1 | A | 1910 | rescue | 3 | 120 | 3 | 60 | paras=2\n", "R6")
rejects("six parachutists", "1 | A | 1910 | rescue | 6 | 120 | 3 | 70 | paras=6\n", "R6")
rejects("formations with formations off", "1 | A | 1910 | formations | 2 | 120 | 3 | 40 | noformations\n", "R6")
rejects("a survive whose clock disagrees", "1 | A | 1910 | survive | 60 | 90 | 3 | 60 | -\n", "R6")
rejects("a par over the clock", "1 | A | 1910 | kills | 20 | 90 | 3 | 95 | -\n", "R7")
rejects("a par no one can make", "1 | A | 1910 | kills | 40 | 90 | 3 | 20 | -\n", "R7")
rejects("eras out of order", GOOD.replace("3 | Charlie | 1940", "3 | Charlie | 1910").replace(
    "2 | Bravo | 1910", "2 | Bravo | 1940"), "R8")
rejects("pressure falling inside an era", """1 | A | 1910 | kills | 20 | 90 | 2 | 40 | cap=9
2 | B | 1910 | kills | 20 | 90 | 3 | 40 | cap=5
""", "R8")
check("the daily pool may mix eras freely",
      build_with(GOOD, daily="1 | D1 | 2001 | kills | 20 | 90 | 3 | 40 | -\n2 | D2 | 1910 | kills | 20 | 90 | 3 | 40 | -\n") is None)

# R9: the copied constants agree with the Lua (run the real constants file)
lua = subprocess.run(["lua", "-e", 'dofile("source/constants.lua") print(Const.KILLS_PER_STAGE, Const.MAX_FIGHTERS)'],
                     capture_output=True, text=True, cwd=HERE)
k, m = map(int, lua.stdout.split())
check("R9 KILLS_PER_STAGE matches the Lua", k == B.KILLS_PER_STAGE)
check("R9 MAX_FIGHTERS matches the Lua", m == B.MAX_FIGHTERS)
# the shipped files build
check("the shipped sorties and daily pool build", B.build() is not None)

print(f"test_build_sorties: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)

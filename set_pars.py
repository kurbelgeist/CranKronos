#!/usr/bin/env python3
"""Write pars into sorties/sorties.txt (or daily.txt) from the sortie probe.

    lua probe_sorties.lua list 5 2> medians.tsv; python3 set_pars.py list medians.tsv

par = ceil(PAR_K x the expert bot's median clear time), rounded up to 5 s:
the bot cranks perfectly and never hesitates, so a human gold needs room.
A survive sortie's par is its length. Run on frozen code, last (the
CranKastle lesson: every rules change invalidates pars), then rebuild.
"""
import math
import re
import sys

PAR_K = 2.2


def main():
    which, tsv = sys.argv[1], sys.argv[2]
    med = {}
    for line in open(tsv):
        p = line.rstrip("\n").split("\t")
        if len(p) == 4 and p[0] == "MEDIAN" and p[1] == which:
            med[int(p[2])] = float(p[3])
    path = "sorties/sorties.txt" if which == "list" else "sorties/daily.txt"
    out = []
    for line in open(path):
        body = line.split("#", 1)[0]
        f = [x.strip() for x in body.split("|")]
        if len(f) == 9 and f[0].isdigit():
            i, goal, n, time = int(f[0]), f[3], int(f[4]), int(f[5])
            if goal == "survive":
                par = n
            else:
                par = int(math.ceil(PAR_K * med.get(i, 0) / 5.0) * 5)
                par = max(par, 10)
                if time:
                    par = min(par, time)
            cells = line.split("|")
            cells[7] = f" {par:<3} "
            line = "|".join(cells)
        out.append(line)
    open(path, "w").write("".join(out))
    print(f"pars written to {path} for {len(med)} sorties")


if __name__ == "__main__":
    main()

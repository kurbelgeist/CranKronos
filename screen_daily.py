#!/usr/bin/env python3
"""Keep only the daily candidates the probe cleared (expert >= 4 of 5), and
renumber. Reads the probe's stderr TSV (CLEAR lines)."""
import sys

def main():
    cleared = set()
    for line in open(sys.argv[1]):
        p = line.rstrip("\n").split("\t")
        if len(p) == 4 and p[0] == "CLEAR" and p[1] == "daily" and p[3] == "1":
            cleared.add(int(p[2]))
    out, k, dropped = [], 0, 0
    for line in open("sorties/daily.txt"):
        f = line.split("|")
        if line.startswith("#") or len(f) != 9:
            out.append(line)
            continue
        if int(f[0]) in cleared:
            k += 1
            f[0] = f"{k:<3}"
            out.append("|".join(f))
        else:
            dropped += 1
    open("sorties/daily.txt", "w").write("".join(out))
    print(f"kept {k}, dropped {dropped}")

if __name__ == "__main__":
    main()

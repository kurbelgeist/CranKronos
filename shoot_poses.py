#!/usr/bin/env python3
"""Launch the poser build in the Playdate Simulator and capture every pose.

    ./make_poser.sh && python3 shoot_poses.py ../screenshots/sim-N

Recipe (memory: playdate-simulator-automation; SKILL 11): kill any stale
simulator (pkill -9, verify with pgrep), launch the binary directly, resolve
the 485x685 window per capture with tools/winlist, `screencapture -l`, crop
the LCD by its colours. Sync: the poser shows a 5-bit pose barcode for its
first 2.0 s only (one poll + capture takes ~0.95 s); we wait for the barcode, then shoot after it has gone, so
review frames are clean (SKILL 9c). Ceremony poses get a strip of 8 frames
0.25 s apart (NN_pose@K.png), a strip PNG and a GIF.
"""
import os
import subprocess
import sys
import time

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SIM = os.path.expanduser("~/Developer/PlaydateSDK/bin/Playdate Simulator.app/Contents/MacOS/Playdate Simulator")
PDX = os.path.join(HERE, "CranKronosPoser.pdx")
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "screenshots", "sim-1")
WINLIST = os.path.join(HERE, "tools", "winlist")
POSE_S = 10.0
STRIP = {"title", "card", "play-1970", "boss-1940", "warp", "death", "done", "results"}
STRIP_N, STRIP_DT = 6, 0.0          # a capture takes ~0.8 s: strip frames are back to back
POSES = [l.split('"')[1] for l in open(os.path.join(HERE, "poser_cycler.lua")) if l.strip().startswith('{ "')]


def find_window():
    out = subprocess.run([WINLIST], capture_output=True, text=True).stdout
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 4 and parts[1].startswith("Playdate Simulator") and parts[3] == "485x685":
            return int(parts[0])
    return None


def crop_lcd(path):
    im = Image.open(path).convert("RGB")
    w, h = im.size
    px = im.load()
    lcd = {(213, 211, 204), (49, 46, 41)}
    top = min(h, 700)
    rows = [y for y in range(0, top) if sum(1 for x in range(0, w, 4) if px[x, y] in lcd) * 4 > w * 0.5]
    cols = [x for x in range(0, w) if sum(1 for y in range(0, top, 4) if px[x, y] in lcd) * 4 > 300]
    if not rows or not cols:
        return im.crop((36, 36, 836, 516))
    return im.crop((min(cols), min(rows), max(cols) + 1, max(rows) + 1))


def to1x(lcd):
    """The LCD at 1x, true 1-bit (the sim's two colours mapped to 0/255)."""
    return lcd.resize((400, 240), Image.NEAREST).convert("L").point(lambda v: 255 if v >= 128 else 0)


def main():
    os.makedirs(OUT, exist_ok=True)
    subprocess.run(["pkill", "-9", "-f", "Playdate Simulator"], capture_output=True)
    time.sleep(2)
    if subprocess.run(["pgrep", "-f", "Playdate Simulator"], capture_output=True).returncode == 0:
        print("a simulator survived pkill; aborting")
        return 1
    log = open(os.path.join(OUT, "sim.log"), "w")
    proc = subprocess.Popen([SIM, PDX], stdout=log, stderr=subprocess.STDOUT)
    time.sleep(7)
    subprocess.run(["osascript", "-e", 'tell application "Playdate Simulator" to activate'], capture_output=True)
    n = len(POSES)

    def grab():
        wid = find_window()
        if wid is None:
            return None
        raw = os.path.join(OUT, "raw.png")
        subprocess.run(["screencapture", "-o", "-x", f"-l{wid}", raw], capture_output=True)
        if not os.path.exists(raw):
            return None
        lcd = to1x(crop_lcd(raw))
        os.remove(raw)
        return lcd

    def pose_of(im):
        px = im.load()
        if px[1, 4] != 255 or px[47, 4] != 255 and px[46, 4] != 0:
            pass
        code = 0
        for k in range(5):
            if px[2 + k * 9 + 4, 4] == 0:
                code |= 1 << k
        # the barcode strip is white behind the cells: require the gap pixels white
        gaps_white = all(px[2 + k * 9 + 8, 4] == 255 for k in range(4))
        return code if gaps_white and px[0, 4] == 255 else -1

    def shoot(i, name, start):
        strip = name in STRIP
        offsets = [2.3 + STRIP_DT * k for k in range(STRIP_N)] if strip else [3.0]
        frames = []
        for k, off in enumerate(offsets):
            while time.time() < start + off:
                time.sleep(0.01)
            im = grab()
            if im is None:
                continue
            frames.append(im)
            if strip:
                im.save(os.path.join(OUT, f"{i + 1:02d}_{name}@{k + 1}.png"))
        if not frames:
            print(f"{name}: capture failed")
            return None
        still = frames[len(frames) // 2] if strip else frames[0]
        out = os.path.join(OUT, f"{i + 1:02d}_{name}.png")
        still.save(out)
        if strip:
            row = Image.new("L", (len(frames) * 404, 244), 64)
            for k, f in enumerate(frames):
                row.paste(f, (k * 404 + 2, 2))
            row.save(os.path.join(OUT, f"{i + 1:02d}_{name}_strip.png"))
            frames[0].save(os.path.join(OUT, f"{i + 1:02d}_{name}.gif"), save_all=True, append_images=frames[1:],
                           duration=800, loop=0)
        print(f"{name}: {len(frames)} frame(s)")
        return out

    # take the poses in whatever order they come round, until every one is in
    shots = {}
    deadline = time.time() + POSE_S * (n * 2 + 2)
    while len(shots) < n and time.time() < deadline:
        im = grab()
        if im is None:
            time.sleep(0.2)
            continue
        code = pose_of(im)
        if 1 <= code <= n and code not in shots:
            out = shoot(code - 1, POSES[code - 1], time.time())
            if out:
                shots[code] = out
    for i, name in enumerate(POSES):
        if i + 1 not in shots:
            print(f"{name}: never appeared")
    shots = [shots[k] for k in sorted(shots)]
    proc.kill()
    subprocess.run(["pkill", "-9", "-f", "Playdate Simulator"], capture_output=True)
    if shots:
        ims = [Image.open(s) for s in shots]
        cols = 4
        rows = (len(ims) + cols - 1) // cols
        sheet = Image.new("L", (cols * 408 + 8, rows * 248 + 8), 64)
        for i, im in enumerate(ims):
            sheet.paste(im, (8 + (i % cols) * 408, 8 + (i // cols) * 248))
        sheet.save(os.path.join(OUT, "contact_sheet.png"))
    log.close()
    warn = open(os.path.join(OUT, "sim.log")).read()
    print(f"done: {len(shots)} shots; sim.log {len(warn)} bytes, {warn.count('inverted rect')} inverted-rect warnings")
    return 0


if __name__ == "__main__":
    sys.exit(main())

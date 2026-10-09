"""Render Playdate SDK bitmap fonts (.fnt + -table-W-H.png) with PIL, so the
mockups use the exact glyphs, widths and tracking the game will draw."""
import glob
import json
import os
import re

from PIL import Image

SDK_FONTS = os.path.expanduser("~/Developer/PlaydateSDK/Resources/Fonts")


class PDFont:
    def __init__(self, fnt_path):
        self.widths, order, self.tracking, self.pairs = {}, [], 0, {}
        for line in open(fnt_path, encoding="utf-8"):
            line = line.rstrip("\n")
            if not line:
                continue
            if line.startswith("--metrics="):
                self.pairs = json.loads(line[len("--metrics="):]).get("pairs", {})
                continue
            if line.startswith("tracking="):
                self.tracking = int(line.split("=")[1])
                continue
            key, _, w = line.rpartition("\t")
            key = key.rstrip("\t")
            ch = " " if key == "space" else key
            self.widths[ch] = int(w)
            order.append(ch)
        base = fnt_path[:-4]
        table = glob.glob(glob.escape(base) + "-table-*-*.png")[0]
        cw, chh = map(int, re.search(r"-table-(\d+)-(\d+)\.png$", table).groups())
        sheet = Image.open(table).convert("RGBA")
        cols = sheet.size[0] // cw
        self.h, self.glyphs = chh, {}
        # The table holds the glyphs in .fnt listing order ("#" is a glyph,
        # not a comment).
        for i, ch in enumerate(order):
            x, y = (i % cols) * cw, (i // cols) * chh
            if y + chh <= sheet.size[1]:
                self.glyphs[ch] = sheet.crop((x, y, x + cw, y + chh))

    def width(self, s):
        w = 0
        for i, ch in enumerate(s):
            w += self.widths.get(ch, self.widths.get("?", 4)) + self.tracking
            if i + 1 < len(s):
                w += self.pairs.get(ch + s[i + 1], [0])[0]
        return max(0, w - self.tracking)

    def draw(self, img, s, x, y, fill=0, anchor="l"):
        """Draw black (fill=0) or white (fill=1) text onto a mode-'1' image."""
        if anchor == "c":
            x -= self.width(s) // 2
        elif anchor == "r":
            x -= self.width(s)
        mask_col = 0 if fill == 0 else 1
        for i, ch in enumerate(s):
            g = self.glyphs.get(ch)
            if g is not None:
                a = g.split()[3]
                lum = g.convert("L")
                # a glyph pixel is ink where it is opaque and dark
                px_a, px_l = a.load(), lum.load()
                for gy in range(g.size[1]):
                    for gx in range(g.size[0]):
                        if px_a[gx, gy] > 128 and px_l[gx, gy] < 128:
                            X, Y = x + gx, y + gy
                            if 0 <= X < img.size[0] and 0 <= Y < img.size[1]:
                                img.putpixel((X, Y), mask_col)
            x += self.widths.get(ch, 4) + self.tracking
            if i + 1 < len(s):
                x += self.pairs.get(ch + s[i + 1], [0])[0]
        return x


def load(rel):
    return PDFont(os.path.join(SDK_FONTS, rel))

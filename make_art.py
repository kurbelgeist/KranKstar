#!/usr/bin/env python3
"""Baked art for KranKstar in the night-atlas look (Kai's pick, mockup B):
the title backdrop (400x240: a huge moon rising on the right, specks, the
lettering), the launcher card (350x155), icon (32x32) and launch image.
Pure 1-bit.

    python3 make_art.py
"""
import math
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "source", "images", "launcher")
FONT = "/System/Library/Fonts/Supplemental/Arial Black.ttf"


def first_sky(name="evening"):
    rows = []
    for line in open(os.path.join(HERE, "puzzles", name + ".txt")):
        s = line.strip()
        if s.startswith("# 1 size"):
            rows = []
            continue
        if rows is not None and s and not s.startswith("#"):
            rows.append(s)
            if len(rows) == len(s):
                return rows
    return rows


def star_poly(x, y, r, inner=0.45):
    pts = []
    for k in range(10):
        a = -math.pi / 2 + k * math.pi / 5
        rr = r if k % 2 == 0 else r * inner
        pts.append((x + math.cos(a) * rr, y + math.sin(a) * rr))
    return pts


def sky_grid(d, rows, x0, y0, cs, lines=True):
    n = len(rows)
    reg = [[ch.lower() for ch in row] for row in rows]
    for r in range(n):
        for c in range(n):
            x, y = x0 + c * cs, y0 + r * cs
            if c < n - 1 and reg[r][c] != reg[r][c + 1]:
                d.rectangle([x + cs - 1, y - 1, x + cs + 1, y + cs + 1], fill=255)
            if r < n - 1 and reg[r][c] != reg[r + 1][c]:
                d.rectangle([x - 1, y + cs - 1, x + cs + 1, y + cs + 1], fill=255)
    d.rectangle([x0 - 2, y0 - 2, x0 + n * cs + 1, y0 + n * cs + 1], outline=255, width=3)
    pts = []
    for r, row in enumerate(rows):
        c = [i for i, ch in enumerate(row) if ch.isupper()][0]
        pts.append((x0 + c * cs + cs // 2, y0 + r * cs + cs // 2))
    if lines:
        d.line(pts, fill=255, width=2)
    for (x, y) in pts:
        d.polygon(star_poly(x, y, cs * 0.42, 0.5), fill=0)
        d.polygon(star_poly(x, y, cs * 0.36), fill=255)


def specks(d, w, h, count=40):
    for i in range(1, count):
        d.point(((i * 97) % w, (i * 53) % h), fill=255)


def observatory(d, x, y, s):
    r = 14 * s
    d.rectangle([x - r, y, x + r, y + 9 * s], fill=255)
    d.pieslice([x - r, y - r, x + r, y + r], 180, 360, fill=255)
    d.line([(x, y), (x + 6 * s, y - r + 2)], fill=0, width=3 * s)
    d.line([(x + 3 * s, y - r // 2), (x + 10 * s, y - r - 5 * s)], fill=255, width=2 * s)
    d.rectangle([x - 3 * s, y + 3 * s, x + 3 * s, y + 9 * s], fill=0)


P_GREY = [0xAA, 0x55] * 4
P_MID = [0xAA, 0x55] * 4


def pattern(img, mask, pat):
    px, mp = img.load(), mask.load()
    w, h = img.size
    for y in range(h):
        row = pat[y % 8]
        for x in range(w):
            if mp[x, y]:
                px[x, y] = 255 if (row >> (7 - x % 8)) & 1 else 0


def night(w, h, mx, my, mr, seed=120):
    """Specks, a few small stars and the big moon with a dithered terminator."""
    img = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(img)
    for i in range(1, seed):
        x, y = (i * 97) % w, (i * 53) % h
        d.point((x, y), fill=255)
        if i % 9 == 0:
            d.polygon(star_poly(x, y, 3), fill=255)
    d.ellipse([mx - mr, my - mr, mx + mr, my + mr], fill=255)
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).ellipse([mx - mr - mr * 5 // 12, my - mr - 10, mx + mr - mr * 5 // 12, my + mr - 10], fill=255)
    pattern(img, m, P_GREY)
    d.ellipse([mx - mr - mr * 7 // 12, my - mr - 10, mx + mr - mr * 7 // 12, my + mr - 10], fill=0)
    for fx, fy, fr in ((0.25, -0.58, 0.13), (0.5, 0.0, 0.09), (0.0, 0.33, 0.17), (0.67, 0.58, 0.08)):
        m = Image.new("L", (w, h), 0)
        a, b, rr = mx + fx * mr, my + fy * mr, fr * mr
        ImageDraw.Draw(m).ellipse([a - rr, b - rr, a + rr, b + rr], fill=255)
        mm = Image.new("L", (w, h), 0)
        ImageDraw.Draw(mm).ellipse([mx - mr, my - mr, mx + mr, my + mr], fill=255)
        mm2 = Image.new("L", (w, h), 0)
        ImageDraw.Draw(mm2).ellipse([mx - mr - mr * 7 // 12, my - mr - 10, mx + mr - mr * 7 // 12, my + mr - 10], fill=255)
        from PIL import ImageChops
        pattern(img, ImageChops.subtract(ImageChops.multiply(m, mm), mm2), P_MID)
    return img, d


TITLE_FONT = "/System/Library/Fonts/Supplemental/Futura.ttc"


def title():
    img, d = night(400, 240, 300, 150, 120)
    d.rectangle([0, 186, 220, 240], fill=0)
    for k in range(12):
        if k % 2 == 0:
            d.line([0, 196 + k * 4, 220 - k * 8, 196 + k * 4], fill=255)
    d.text((14, 20), "KranKstar", font=ImageFont.truetype(TITLE_FONT, 50), fill=255)
    return img.point(lambda v: 255 if v > 127 else 0).convert("1")


def card():
    img, d = night(350, 155, 280, 92, 80, 70)
    d.text((14, 40), "KranKstar", font=ImageFont.truetype(TITLE_FONT, 44), fill=255)
    pts = [(30, 120), (80, 104), (120, 132), (166, 110)]
    d.line(pts, fill=255, width=2)
    for x, y in pts:
        d.polygon(star_poly(x, y, 7), fill=255)
    return img.point(lambda v: 255 if v > 127 else 0).convert("1")


def launch():
    img = title().convert("L")
    d = ImageDraw.Draw(img)
    pts = [(40, 120), (90, 98), (130, 132), (170, 104)]
    d.line(pts, fill=255, width=2)
    for x, y in pts:
        d.polygon(star_poly(x, y, 8), fill=255)
    return img.convert("1")


def icon():
    img = Image.new("L", (32, 32), 255)
    d = ImageDraw.Draw(img)
    d.polygon(star_poly(16, 17, 15, 0.45), fill=0)
    d.ellipse([22, 2, 29, 9], fill=0)
    return img.convert("1")


def main():
    os.makedirs(OUT, exist_ok=True)
    title().save(os.path.join(HERE, "source", "images", "title.png"))
    card().save(os.path.join(OUT, "card.png"))
    launch().save(os.path.join(OUT, "launchImage.png"))
    icon().save(os.path.join(OUT, "icon.png"))
    print("launcher art ->", OUT)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""G2 art-direction mockups for KranKstar: three different looks, each as a
title screen and a real gameplay screen (Night 3, five stars placed, cursor
mid-sky), true 1-bit 400x240 with the game's own fonts.

    python3 mockup.py            # -> ../screenshots/mockups/{A,B,C}_{title,play}.png + sheet.png

A  Ink chart   white paper, black ink, regions told apart by printed textures
B  Night atlas dark sky, regions as solid tinted masses split by black gutters
C  Toy tiles   white field, every region a raised tile with a drop shadow,
               chunky pixel stars and an owl astronomer mascot
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "tools"))
import snap_render as SR  # noqa: E402

OUT = os.path.join(HERE, "..", "screenshots", "mockups")
SUP = "/System/Library/Fonts/Supplemental/"
TITLE_CONCEPT = os.path.join(HERE, "..", "art", "title-concept.png")


# ------------------------------------------------------------------ the sky

def sky(name="night", k=3):
    rows, cur = [], None
    for line in open(os.path.join(HERE, "puzzles", name + ".txt")):
        s = line.strip()
        if s.startswith("# ") and " size " in s:
            cur = int(s.split()[1])
            continue
        if cur == k and s and not s.startswith("#"):
            rows.append(s)
            if len(rows) == len(s):
                break
    n = len(rows)
    reg = [[ord(ch.lower()) - 97 for ch in r] for r in rows]
    sol = [[i for i, ch in enumerate(r) if ch.isupper()][0] for r in rows]
    return n, reg, sol


def colouring(n, reg, k=4):
    """Greedy colouring of the region adjacency graph, most-connected first."""
    adj = {i: set() for i in range(n)}
    for r in range(n):
        for c in range(n):
            for dr, dc in ((0, 1), (1, 0)):
                rr, cc = r + dr, c + dc
                if rr < n and cc < n and reg[r][c] != reg[rr][cc]:
                    adj[reg[r][c]].add(reg[rr][cc])
                    adj[reg[rr][cc]].add(reg[r][c])
    col = {}
    for g in sorted(adj, key=lambda g: -len(adj[g])):
        used = {col[h] for h in adj[g] if h in col}
        col[g] = next(i for i in range(k) if i not in used)
    return col


N, REG, SOL = sky()
PLACED = [0, 2, 3, 5, 6]          # rows with their star in
CUR = (4, 2)                      # cursor row, col
DOTS = [(1, 0), (4, 6)]
COL = colouring(N, REG)


def ruled_out(r, c):
    for rr in PLACED:
        cc = SOL[rr]
        if rr == r and cc == c:
            return False
        if rr == r or cc == c or (abs(rr - r) <= 1 and abs(cc - c) <= 1) or REG[rr][cc] == REG[r][c]:
            return True
    return False


# ------------------------------------------------------------------ drawing kit

class Canvas:
    def __init__(self, bg):
        self.im = Image.new("L", (400, 240), bg)
        self.d = ImageDraw.Draw(self.im)

    def mask_paint(self, drawfn, pat=None, ink=255):
        m = Image.new("L", (400, 240), 0)
        drawfn(ImageDraw.Draw(m))
        if pat is None:
            self.im.paste(ink, (0, 0), m)
        else:
            px, mp = self.im.load(), m.load()
            for y in range(240):
                row = pat[y % len(pat)]
                for x in range(400):
                    if mp[x, y]:
                        px[x, y] = 255 if (row >> (7 - x % 8)) & 1 else 0

    def text(self, path, s, x, y, ink=255, align="left"):
        widths, glyphs, tr, h = SR.font(path)
        w = sum(widths.get(c, 6) + tr for c in s) - tr
        if align == "center":
            x -= w // 2
        elif align == "right":
            x -= w
        for c in s:
            g = glyphs.get(c)
            if g:
                self.im.paste(ink, (int(x), int(y)), g)
            x += widths.get(c, 6) + tr
        return w

    def ttf(self, file, size, s, x, y, ink=255, anchor="la", stroke=0, stroke_ink=0):
        f = ImageFont.truetype(SUP + file, size)
        self.d.text((x, y), s, font=f, fill=ink, anchor=anchor, stroke_width=stroke, stroke_fill=stroke_ink)

    def done(self):
        return self.im.point(lambda v: 255 if v > 127 else 0).convert("1")


def star_pts(x, y, r, inner=0.45, rot=0.0):
    pts = []
    for k in range(10):
        a = -math.pi / 2 + k * math.pi / 5 + rot
        rr = r if k % 2 == 0 else r * inner
        pts.append((x + math.cos(a) * rr, y + math.sin(a) * rr))
    return pts


# patterns: one byte per row, 1 = white
P_GREY = [0xAA, 0x55] * 4
P_DARK = [0x88, 0x00, 0x22, 0x00] * 2
P_LIGHT = [0x77, 0xFF, 0xDD, 0xFF] * 2          # sparse black dots on white
P_DIAG = [0x7F, 0xBF, 0xDF, 0xEF, 0xF7, 0xFB, 0xFD, 0xFE]  # thin black diagonals on white
P_HORIZ = [0xFF, 0xFF, 0x00, 0xFF, 0xFF, 0xFF, 0x00, 0xFF]
P_CROSS = [0xFF, 0xF7, 0xE3, 0xF7, 0xFF, 0x7F, 0x3E, 0x7F]
P_DOTS3 = [0xFF, 0xBB, 0xFF, 0xEE] * 2
P_MID = [0xAA, 0x55] * 4
P_DARKER = [0x80, 0x00, 0x08, 0x00] * 2
P_75 = [0xEE, 0xBB] * 4


def layout(cs, x0=None, y0=None, area=(0, 0, 240, 240)):
    size = N * cs
    ax, ay, aw, ah = area
    return (ax + (aw - size) // 2 if x0 is None else x0), (ay + (ah - size) // 2 if y0 is None else y0)


def walls(cv, x0, y0, cs, width, ink, gutter=False):
    for r in range(N):
        for c in range(N):
            x, y = x0 + c * cs, y0 + r * cs
            if c < N - 1 and REG[r][c] != REG[r][c + 1]:
                cv.d.rectangle([x + cs - width // 2, y - (width // 2), x + cs + (width - 1) // 2, y + cs + width // 2], fill=ink)
            if r < N - 1 and REG[r][c] != REG[r + 1][c]:
                cv.d.rectangle([x - width // 2, y + cs - width // 2, x + cs + width // 2, y + cs + (width - 1) // 2], fill=ink)
    cv.d.rectangle([x0 - width // 2 - 1, y0 - width // 2 - 1, x0 + N * cs + width // 2, y0 + N * cs + width // 2],
                   outline=ink, width=width)


def hair(cv, x0, y0, cs, ink, step=2):
    for r in range(N):
        for c in range(N):
            x, y = x0 + c * cs, y0 + r * cs
            if c < N - 1 and REG[r][c] == REG[r][c + 1]:
                for yy in range(y + 3, y + cs - 2, step):
                    cv.d.point((x + cs, yy), fill=ink)
            if r < N - 1 and REG[r][c] == REG[r + 1][c]:
                for xx in range(x + 3, x + cs - 2, step):
                    cv.d.point((xx, y + cs), fill=ink)


# ------------------------------------------------------------------ A: ink chart

TEX_A = [None, P_DIAG, P_LIGHT, P_HORIZ]


def a_play():
    cv = Canvas(255)
    cs = 32
    x0, y0 = layout(cs, x0=8, y0=8)
    for r in range(N):
        for c in range(N):
            t = TEX_A[COL[REG[r][c]]]
            if t:
                x, y = x0 + c * cs, y0 + r * cs
                cv.mask_paint(lambda d: d.rectangle([x, y, x + cs - 1, y + cs - 1], fill=255), t)
    hair(cv, x0, y0, cs, 0, 3)
    walls(cv, x0, y0, cs, 4, 0)
    for r in range(N):
        for c in range(N):
            x, y = x0 + c * cs + cs // 2, y0 + r * cs + cs // 2
            if r in PLACED and SOL[r] == c:
                cv.d.ellipse([x - 13, y - 13, x + 13, y + 13], fill=255)
                cv.d.polygon(star_pts(x, y, 13), fill=0)
            elif (r, c) in DOTS:
                cv.d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=0)
            elif ruled_out(r, c):
                cv.d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=255)
                cv.d.ellipse([x - 1, y - 1, x + 1, y + 1], fill=0)
    r, c = CUR
    x, y = x0 + c * cs, y0 + r * cs
    cv.d.rectangle([x - 3, y - 3, x + cs + 2, y + cs + 2], outline=0, width=3)
    cv.d.rectangle([x - 1, y - 1, x + cs, y + cs], outline=255, width=1)
    # the crank's row: an ink arrow at the left margin
    # panel: an ink sidebar on the right, black like the cover's lettering
    px = 244
    cv.d.rectangle([px, 0, 399, 239], fill=0)
    cv.text("fonts/Roobert-11-Bold", "NIGHT  3", px + 12, 10)
    cv.text("fonts/Roobert-11-Bold", "1:42", 390, 10, align="right")
    for k in range(N):
        sx = px + 18 + k * 20
        if k < len(PLACED):
            cv.d.polygon(star_pts(sx, 44, 8), fill=255)
        else:
            cv.d.polygon(star_pts(sx, 44, 8), outline=255)
    # the region under the cursor, drawn big with its own texture
    cells = [(rr, cc) for rr in range(N) for cc in range(N) if REG[rr][cc] == REG[CUR[0]][CUR[1]]]
    r0 = min(p[0] for p in cells); c0 = min(p[1] for p in cells)
    s = 14
    for rr, cc in cells:
        xx, yy = px + 20 + (cc - c0) * s, 70 + (rr - r0) * s
        cv.d.rectangle([xx, yy, xx + s - 1, yy + s - 1], fill=255)
    cv.text("fonts/Roobert-10-Bold", "region", px + 96, 74)
    cv.text("fonts/Roobert-10-Bold", "open", px + 96, 90)
    # observatory woodcut at the bottom
    ox, oy = px + 78, 214
    cv.d.rectangle([px, oy + 8, 399, 239], fill=255)
    cv.d.pieslice([ox - 30, oy - 30, ox + 30, oy + 30], 180, 360, fill=255)
    cv.d.rectangle([ox - 30, oy, ox + 30, oy + 10], fill=255)
    cv.d.line([ox, oy, ox + 20, oy - 38], fill=255, width=6)
    cv.d.line([ox, oy - 2, ox + 12, oy - 30], fill=0, width=3)
    for k in range(6):
        cv.d.line([px + 4 + k * 26, 236, px + 20 + k * 26, 230], fill=0, width=2)
    return cv.done()


def a_title():
    cv = Canvas(255)
    if os.path.exists(TITLE_CONCEPT):
        src = Image.open(TITLE_CONCEPT).convert("L")
        w, h = src.size
        s = max(400 / w, 240 / h)
        src = src.resize((round(w * s), round(h * s)), Image.LANCZOS)
        x0 = (src.size[0] - 400) // 2
        y0 = (src.size[1] - 240) // 2
        src = src.crop((x0, y0, x0 + 400, y0 + 240))
        cv.im.paste(src.point(lambda v: 255 if v > 110 else 0), (0, 0))
    else:
        # stand-in woodcut: black night, hills with white cut lines, the observatory
        cv.d.rectangle([0, 0, 399, 239], fill=0)
        cv.d.pieslice([-200, 150, 300, 420], 180, 360, fill=255)
        cv.d.pieslice([180, 170, 620, 420], 180, 360, fill=255)
        for k in range(10):
            cv.d.arc([-170 + k * 4, 170 + k * 9, 270 - k * 4, 400], 200, 340, fill=0, width=2)
        ox, oy = 92, 150
        cv.d.rectangle([ox - 34, oy, ox + 34, oy + 24], fill=0)
        cv.d.pieslice([ox - 34, oy - 34, ox + 34, oy + 34], 180, 360, fill=0)
        cv.d.line([ox, oy - 4, ox + 30, oy - 52], fill=0, width=10)
        cv.d.line([ox + 2, oy - 8, ox + 24, oy - 44], fill=255, width=2)
        for x, y, r in ((250, 46, 14), (318, 92, 10), (230, 120, 9), (360, 40, 7), (300, 150, 8)):
            cv.d.polygon(star_pts(x, y, r), fill=255)
        cv.d.line([(250, 46), (318, 92), (300, 150), (230, 120), (250, 46)], fill=255, width=1)
        cv.d.ellipse([340, 110, 372, 142], fill=255)
        cv.d.ellipse([350, 104, 382, 136], fill=0)
    cv.ttf("Impact.ttf", 50, "KranKstar", 14, 8, ink=255, stroke=4, stroke_ink=0)
    cv.d.rectangle([12, 212, 140, 232], fill=0)
    cv.text("fonts/Roobert-11-Bold", "press A", 22, 214)
    return cv.done()


# ------------------------------------------------------------------ B: night atlas

TEX_B = [P_GREY, P_DARK, P_75, P_DARKER]


def b_play():
    cv = Canvas(0)
    # the sky behind everything: faint specks
    for i in range(1, 90):
        cv.d.point(((i * 97) % 400, (i * 53) % 240), fill=255)
    cs = 32
    x0, y0 = layout(cs, x0=6, y0=8)
    g = 3
    for r in range(N):
        for c in range(N):
            x, y = x0 + c * cs, y0 + r * cs
            k = REG[r][c]
            l = g if c == 0 or REG[r][c - 1] != k else 0
            t = g if r == 0 or REG[r - 1][c] != k else 0
            rr = g if c == N - 1 or REG[r][c + 1] != k else 0
            b = g if r == N - 1 or REG[r + 1][c] != k else 0
            cv.mask_paint(lambda d: d.rectangle([x + l // 2 + (1 if l else 0), y + t // 2 + (1 if t else 0),
                                                 x + cs - 1 - rr // 2, y + cs - 1 - b // 2], fill=255), TEX_B[COL[k]])
    # stars: fat white with a black ring, glowing rays
    for r in range(N):
        for c in range(N):
            x, y = x0 + c * cs + cs // 2, y0 + r * cs + cs // 2
            if r in PLACED and SOL[r] == c:
                cv.d.ellipse([x - 14, y - 14, x + 14, y + 14], fill=0)
                for a in range(8):
                    ang = a * math.pi / 4
                    cv.d.line([x + math.cos(ang) * 10, y + math.sin(ang) * 10,
                               x + math.cos(ang) * 14, y + math.sin(ang) * 14], fill=255, width=1)
                cv.d.polygon(star_pts(x, y, 11, 0.42), fill=255)
            elif (r, c) in DOTS:
                cv.d.ellipse([x - 5, y - 5, x + 5, y + 5], fill=0)
                cv.d.ellipse([x - 3, y - 3, x + 3, y + 3], fill=255)
            elif ruled_out(r, c):
                cv.d.ellipse([x - 3, y - 3, x + 3, y + 3], fill=0)
    r, c = CUR
    x, y = x0 + c * cs, y0 + r * cs
    cv.d.rectangle([x - 2, y - 2, x + cs + 1, y + cs + 1], outline=255, width=3)
    cv.d.rectangle([x + 1, y + 1, x + cs - 2, y + cs - 2], outline=0, width=1)
    cv.d.polygon(star_pts(x + cs // 2, y + cs // 2, 11, 0.42), outline=255)
    # panel: big moon phase that fills as stars are placed, the count and clock
    px = 248
    mx, my, mr = px + 76, 82, 54
    cv.d.ellipse([mx - mr, my - mr, mx + mr, my + mr], fill=255)
    frac = len(PLACED) / N
    cv.d.ellipse([mx - mr + int(2 * mr * frac), my - mr - 4, mx + mr + int(2 * mr * frac), my + mr + 4], fill=0)
    for a, b, rr in ((mx - 20, my - 18, 7), (mx - 34, my + 14, 5), (mx + 2, my + 26, 4)):
        cv.d.ellipse([a - rr, b - rr, a + rr, b + rr], fill=0)
    cv.text("fonts/Roobert-24-Medium", f"{len(PLACED)}/{N}", px + 76, 150, align="center")
    cv.text("fonts/Roobert-11-Bold", "NIGHT 3", px + 10, 214)
    cv.text("fonts/Roobert-11-Bold", "1:42", 392, 214, align="right")
    return cv.done()


def b_title():
    cv = Canvas(0)
    for i in range(1, 120):
        x, y = (i * 97) % 400, (i * 53) % 240
        cv.d.point((x, y), fill=255)
        if i % 9 == 0:
            cv.d.polygon(star_pts(x, y, 3), fill=255)
    # a huge moon rising on the right, dithered at the terminator
    mx, my, mr = 300, 150, 120
    cv.d.ellipse([mx - mr, my - mr, mx + mr, my + mr], fill=255)
    cv.mask_paint(lambda d: d.ellipse([mx - mr - 50, my - mr - 10, mx + mr - 50, my + mr - 10], fill=255), P_GREY)
    cv.d.ellipse([mx - mr - 70, my - mr - 10, mx + mr - 70, my + mr - 10], fill=0)
    for a, b, rr in ((330, 80, 16), (360, 150, 11), (300, 190, 20), (380, 220, 9)):
        cv.mask_paint(lambda d: d.ellipse([a - rr, b - rr, a + rr, b + rr], fill=255), P_MID)
    # a walled mini-sky in the moon's shadow with its constellation
    cv.d.line([(40, 120), (90, 98), (130, 132), (170, 104)], fill=255, width=2)
    for x, y in ((40, 120), (90, 98), (130, 132), (170, 104)):
        cv.d.polygon(star_pts(x, y, 9), fill=255)
    cv.ttf("Futura.ttc", 50, "KranKstar", 14, 20, ink=255)
    cv.text("fonts/Roobert-11-Bold", "star battle puzzles", 18, 78)
    cv.d.rectangle([0, 186, 220, 240], fill=0)
    for k in range(12):
        cv.d.line([0, 196 + k * 4, 220 - k * 8, 196 + k * 4], fill=255 if k % 2 == 0 else 0)
    cv.d.rectangle([14, 208, 108, 228], fill=0)
    cv.text("fonts/Roobert-11-Bold", "press A", 22, 210)
    return cv.done()


# ------------------------------------------------------------------ C: toy tiles

STAR16 = [
    "......XX......",
    ".....XXXX.....",
    ".....XXXX.....",
    "....XXXXXX....",
    "XXXXXXXXXXXXXX",
    ".XXXXXXXXXXXX.",
    "..XXXXXXXXXX..",
    "...XXXXXXXX...",
    "...XXXXXXXX...",
    "..XXXXXXXXXX..",
    "..XXXX..XXXX..",
    ".XXX......XXX.",
    ".XX........XX.",
]


def sprite(cv, rows, x, y, scale, ink=0, outline=None):
    h, w = len(rows), len(rows[0])
    if outline is not None:
        for yy in range(h):
            for xx in range(w):
                if rows[yy][xx] == "X":
                    cv.d.rectangle([x + xx * scale - 1, y + yy * scale - 1, x + (xx + 1) * scale, y + (yy + 1) * scale], fill=outline)
    for yy in range(h):
        for xx in range(w):
            if rows[yy][xx] == "X":
                cv.d.rectangle([x + xx * scale, y + yy * scale, x + (xx + 1) * scale - 1, y + (yy + 1) * scale - 1], fill=ink)


OWL = [
    "....XXXXXXXXXXXX....",
    "...XXXXXXXXXXXXXX...",
    "..XX............XX..",
    ".XX..XXXX..XXXX..XX.",
    ".X..X....XX....X..X.",
    ".X..X.XX.XX.XX.X..X.",
    ".X..X.XX.XX.XX.X..X.",
    ".X..X....XX....X..X.",
    ".X...XXXX..XXXX...X.",
    ".X.......XX.......X.",
    ".X........X.......X.",
    ".XX..............XX.",
    ".X.XX..........XX.X.",
    ".X...XXX....XXX...X.",
    ".X......XXXX......X.",
    "..X..............X..",
    "...XX..........XX...",
    ".....XXXXXXXXXX.....",
    "......X......X......",
    ".....XXX....XXX.....",
]


def c_tiles(cv, x0, y0, cs, gut=2, sh=3):
    for r in range(N):
        for c in range(N):
            x, y = x0 + c * cs, y0 + r * cs
            k = REG[r][c]
            l = gut if c == 0 or REG[r][c - 1] != k else 0
            t = gut if r == 0 or REG[r - 1][c] != k else 0
            rr = gut if c == N - 1 or REG[r][c + 1] != k else 0
            b = gut if r == N - 1 or REG[r + 1][c] != k else 0
            cv.d.rectangle([x + l, y + t, x + cs - 1 - rr, y + cs - 1 - b], fill=0)
    # the face of each tile, lifted up-left by the shadow height, with a black rim
    for r in range(N):
        for c in range(N):
            x, y = x0 + c * cs - sh, y0 + r * cs - sh
            k = REG[r][c]
            l = gut + 1 if c == 0 or REG[r][c - 1] != k else -1
            t = gut + 1 if r == 0 or REG[r - 1][c] != k else -1
            rr = gut + 1 if c == N - 1 or REG[r][c + 1] != k else -1
            b = gut + 1 if r == N - 1 or REG[r + 1][c] != k else -1
            cv.d.rectangle([x + l, y + t, x + cs - 1 - rr, y + cs - 1 - b], fill=255)
            if COL[k] == 1:
                cv.mask_paint(lambda d: d.rectangle([x + l, y + t, x + cs - 1 - rr, y + cs - 1 - b], fill=255), P_DOTS3)


def c_play():
    cv = Canvas(255)
    cv.mask_paint(lambda d: d.rectangle([0, 0, 399, 239], fill=255), P_LIGHT)
    cs = 32
    x0, y0 = layout(cs, x0=10, y0=10)
    cv.d.rectangle([x0 - 4, y0 - 4, x0 + N * cs + 1, y0 + N * cs + 1], fill=0)
    c_tiles(cv, x0, y0, cs)
    for r in range(N):
        for c in range(N):
            x, y = x0 + c * cs - 3, y0 + r * cs - 3
            if r in PLACED and SOL[r] == c:
                sprite(cv, STAR16, x + 2, y + 3, 2, ink=0)
            elif (r, c) in DOTS:
                cv.d.rectangle([x + 12, y + 12, x + 19, y + 19], fill=0)
            elif ruled_out(r, c):
                cv.d.rectangle([x + 14, y + 14, x + 17, y + 17], fill=0)
    r, c = CUR
    x, y = x0 + c * cs - 3, y0 + r * cs - 3
    for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1)):
        sx, sy = (x - 3 if dx == 0 else x + cs - 6), (y - 3 if dy == 0 else y + cs - 6)
        cv.d.rectangle([sx, sy, sx + 8, sy + 8], fill=0)
        cv.d.rectangle([sx + 2, sy + 2, sx + 6, sy + 6], fill=255)
    # panel: the owl at its telescope, a speech bubble, star pips
    px = 250
    cv.d.rounded_rectangle([px, 6, 394, 70], 8, fill=0)
    cv.d.rounded_rectangle([px + 2, 4, 392, 66], 8, fill=255, outline=0, width=2)
    cv.text("fonts/Roobert-11-Bold", "NIGHT 3", px + 10, 10, ink=0)
    cv.text("fonts/Roobert-11-Bold", "1:42", 384, 10, ink=0, align="right")
    for k in range(N):
        sx = px + 12 + k * 19
        if k < len(PLACED):
            sprite(cv, STAR16, sx - 2, 36, 1, ink=0)
        else:
            cv.d.rectangle([sx + 4, 40, sx + 8, 44], outline=0)
    cv.d.rounded_rectangle([px + 6, 86, 390, 130], 10, fill=0)
    cv.d.rounded_rectangle([px + 4, 84, 388, 126], 10, fill=255, outline=0, width=2)
    cv.d.polygon([(px + 40, 126), (px + 56, 126), (px + 44, 142)], fill=0)
    cv.text("fonts/Roobert-10-Bold", "Stars never touch,", px + 14, 90, ink=0)
    cv.text("fonts/Roobert-10-Bold", "not even corners!", px + 14, 106, ink=0)
    sprite(cv, OWL, px + 14, 150, 4, ink=0)
    # telescope on a tripod
    cv.d.line([px + 110, 160, px + 140, 146], fill=0, width=8)
    cv.d.line([px + 118, 162, px + 108, 232], fill=0, width=3)
    cv.d.line([px + 118, 162, px + 132, 232], fill=0, width=3)
    return cv.done()


def c_title():
    cv = Canvas(255)
    cv.mask_paint(lambda d: d.rectangle([0, 0, 399, 239], fill=255), P_LIGHT)
    # a strip of raised tiles behind the title
    for k, (x, w) in enumerate(((14, 74), (92, 60), (156, 92), (252, 54), (310, 76))):
        cv.d.rectangle([x + 4, 22, x + w + 4, 96], fill=0)
        cv.d.rectangle([x, 18, x + w, 92], fill=255, outline=0, width=2)
        if k % 2:
            cv.mask_paint(lambda d: d.rectangle([x + 2, 20, x + w - 2, 90], fill=255), P_DOTS3)
    cv.ttf("Arial Black.ttf", 44, "KranKstar", 200, 56, ink=0, anchor="mm", stroke=3, stroke_ink=255)
    sprite(cv, OWL, 40, 120, 5, ink=0)
    cv.d.line([150, 142, 214, 112], fill=0, width=12)
    cv.d.line([206, 110, 222, 102], fill=0, width=16)
    cv.d.line([170, 140, 154, 236], fill=0, width=4)
    cv.d.line([170, 140, 190, 236], fill=0, width=4)
    for x, y, s in ((262, 112, 3), (330, 150, 2), (300, 200, 2), (366, 118, 2)):
        sprite(cv, STAR16, x, y, s, ink=0, outline=255)
    cv.d.rounded_rectangle([250, 206, 344, 230], 8, fill=0)
    cv.text("fonts/Roobert-11-Bold", "press A", 297, 210, align="center")
    return cv.done()


def main():
    os.makedirs(OUT, exist_ok=True)
    shots = []
    for name, fn in (("A_title", a_title), ("A_play", a_play), ("B_title", b_title), ("B_play", b_play),
                     ("C_title", c_title), ("C_play", c_play)):
        im = fn()
        im.save(os.path.join(OUT, name + ".png"))
        shots.append(im)
    sheet = Image.new("L", (2 * 410 + 10, 3 * 250 + 10), 128)
    for i, im in enumerate(shots):
        sheet.paste(im.convert("L"), (10 + (i % 2) * 410, 10 + (i // 2) * 250))
    sheet.save(os.path.join(OUT, "sheet.png"))
    print("mockups ->", OUT)


if __name__ == "__main__":
    main()

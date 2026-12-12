#!/usr/bin/env python3
"""Rasterise the op lists tools/snap.lua wrote into 400x240 1-bit PNGs (and a
2x contact sheet). Approximate: Playdate stroke and fill rules are mimicked,
not reproduced, but layout, scale and text are real.
    python3 tools/snap_render.py <dir>
"""
import glob, json, os, sys
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = {}


def font(path):
    if path in FONTS:
        return FONTS[path]
    base = os.path.join(HERE, "source", path)
    widths, order, tracking = {}, [], 0
    for line in open(base + ".fnt", encoding="utf-8"):
        line = line.rstrip("\n")
        if line.startswith("tracking="):
            tracking = int(line.split("=")[1])
        elif "\t" in line and not line.startswith("--"):
            parts = [x for x in line.split("\t") if x != ""]
            if len(parts) != 2:
                continue
            ch, w = parts
            if len(ch) == 2 and ch.isascii():
                break  # kerning pairs follow the glyph list
            ch = " " if ch == "space" else ch
            widths[ch] = int(w)
            order.append(ch)
    tab = glob.glob(base + "-table-*.png")[0]
    cw, ch_ = [int(v) for v in tab[:-4].split("-")[-2:]]
    im = Image.open(tab).convert("RGBA")  # P tables carry transparency
    cols = im.size[0] // cw
    glyphs = {}
    for i, c in enumerate(order):
        x, y = (i % cols) * cw, (i // cols) * ch_
        g = im.crop((x, y, x + cw, y + ch_))
        a = g.split()[3]
        lum = g.convert("L")
        mask = Image.eval(Image.merge("LA", (lum, a)).convert("LA").split()[1], lambda v: 255 if v > 127 else 0)
        dark = Image.eval(lum, lambda v: 255 if v < 128 else 0)
        m = Image.new("L", g.size, 0)
        m.paste(dark, (0, 0), mask)
        glyphs[c] = m
    FONTS[path] = (widths, glyphs, tracking, ch_)
    return FONTS[path]


def pattern_fill(canvas, mask, pat):
    px, mp = canvas.load(), mask.load()
    w, h = canvas.size
    for y in range(h):
        row = pat[y % 8]
        for x in range(w):
            if mp[x, y]:
                px[x, y] = 255 if (row >> (7 - x % 8)) & 1 else 0


def render(ops):
    cv = Image.new("L", (400, 240), 0)
    color, pat, lw, mode = 255, None, 1, "copy"
    clip = [None]

    def paint(drawfn):
        m = Image.new("L", (400, 240), 0)
        drawfn(ImageDraw.Draw(m))
        if clip[0]:
            x, y, w, h = clip[0]
            c = Image.new("L", (400, 240), 0)
            ImageDraw.Draw(c).rectangle([x, y, x + w - 1, y + h - 1], fill=255)
            from PIL import ImageChops
            m = ImageChops.multiply(m, c)
        if pat:
            pattern_fill(cv, m, pat)
        else:
            cv.paste(color, (0, 0), m)

    for op in ops:
        k, a = op[0], op[1:]
        if k == "clear":
            cv.paste(255 if a[0] == 1 else 0, (0, 0, 400, 240))
        elif k == "setColor":
            color, pat = (255 if a[0] == 1 else 0), None
            if a[0] == 2:
                color = None
        elif k == "setPattern":
            pat = a[0]
        elif k == "setLineWidth":
            lw = max(1, int(a[0]))
        elif k == "setClipRect":
            clip[0] = a
        elif k == "clearClipRect":
            clip[0] = None
        elif k == "setImageDrawMode":
            mode = a[0]
        elif color is None and not pat:
            continue
        elif k == "fillRect":
            x, y, w, h = a
            if w > 0 and h > 0:
                paint(lambda d: d.rectangle([x, y, x + w - 1, y + h - 1], fill=255))
        elif k == "drawRect":
            x, y, w, h = a
            paint(lambda d: d.rectangle([x, y, x + w - 1, y + h - 1], outline=255, width=lw))
        elif k in ("fillRoundRect", "drawRoundRect"):
            x, y, w, h, r = a
            if k == "fillRoundRect":
                paint(lambda d: d.rounded_rectangle([x, y, x + w - 1, y + h - 1], r, fill=255))
            else:
                paint(lambda d: d.rounded_rectangle([x, y, x + w - 1, y + h - 1], r, outline=255, width=lw))
        elif k == "drawLine":
            x1, y1, x2, y2 = a
            paint(lambda d: d.line([x1, y1, x2, y2], fill=255, width=lw))
        elif k in ("fillPolygon", "drawPolygon", "fillTriangle"):
            pts = list(zip(a[0::2], a[1::2]))
            if k == "drawPolygon":
                paint(lambda d: d.polygon(pts, outline=255))
            else:
                paint(lambda d: d.polygon(pts, fill=255))
        elif k in ("fillCircleAtPoint", "drawCircleAtPoint"):
            x, y, r = a
            box = [x - r, y - r, x + r, y + r]
            if k == "fillCircleAtPoint":
                paint(lambda d: d.ellipse(box, fill=255))
            else:
                paint(lambda d: d.ellipse(box, outline=255, width=lw))
        elif k == "fillEllipseInRect":
            x, y, w, h = a
            paint(lambda d: d.ellipse([x, y, x + w, y + h], fill=255))
        elif k == "image":
            path, x, y = a
            im = Image.open(os.path.join(HERE, "source", path + ".png")).convert("L")
            cv.paste(im, (int(x), int(y)))
        elif k == "text":
            path, s, x, y = a
            widths, glyphs, tr, _ = font(path)
            ink = 255 if mode == "fillWhite" else 0
            for c in s:
                g = glyphs.get(c)
                if g:
                    cv.paste(ink, (int(x), int(y)), g)
                x += widths.get(c, 6) + tr
    return cv.point(lambda v: 255 if v > 127 else 0)


def main():
    d = sys.argv[1]
    outs = []
    for f in sorted(glob.glob(os.path.join(d, "*.json"))):
        im = render(json.load(open(f)))
        p = f[:-5] + ".png"
        im.convert("1").save(p)
        outs.append(im)
    cols = 3
    sheet = Image.new("L", (cols * 410, ((len(outs) + cols - 1) // cols) * 250), 128)
    for i, im in enumerate(outs):
        sheet.paste(im, ((i % cols) * 410 + 5, (i // cols) * 250 + 5))
    sheet.save(os.path.join(d, "sheet.png"))
    print(len(outs), "frames ->", d)


if __name__ == "__main__":
    main()

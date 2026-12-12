#!/usr/bin/env python3
"""Tests for build_puzzles.py: the interesting cases are the rejections."""
import os
import shutil
import sys
import tempfile

import build_puzzles as BP
import starsolve as S

HERE = os.path.dirname(os.path.abspath(__file__))
passes = fails = 0


def ok(cond, msg):
    global passes, fails
    if cond:
        passes += 1
    else:
        fails += 1
        print("FAIL:", msg)


def first_sky(name="dusk"):
    skies = BP.parse(open(os.path.join(HERE, "puzzles", name + ".txt")).read(), name)
    return skies[0]


def rejects(head, rows, why):
    try:
        BP.check(head, rows)
    except BP.Bad as e:
        ok(True, why)
        return str(e)
    ok(False, why + " (was accepted)")
    return ""


head, rows = first_sky()
n = head[1]
ok(BP.check(head, rows)["n"] == n, "the first shipped sky passes")

# a star moved one cell along its row: no longer a valid answer (or proved elsewhere)
r0 = rows[0]
c = [i for i, ch in enumerate(r0) if ch.isupper()][0]
moved = list(r0.lower())
moved[(c + 1) % n] = moved[(c + 1) % n].upper()
rejects(head, ["".join(moved)] + rows[1:], "a moved star is rejected")

# two stars in one row
two = list(r0)
two[(c + 2) % n] = two[(c + 2) % n].upper()
rejects(head, ["".join(two)] + rows[1:], "two stars in a row are rejected")

# a region letter out of range
bad = list(rows[1])
bad[0] = "z" if bad[0].islower() else "Z"
rejects(head, [rows[0], "".join(bad)] + rows[2:], "an unknown region letter is rejected")

# a wrong header grade
rejects((head[0], head[1], head[2] + 1, head[3]), rows, "a wrong grade is rejected")

# a wrong size
rejects((head[0], n + 1, head[2], head[3]), rows, "a wrong size is rejected")

# an ambiguous sky: merge two regions into one name (now n-1 regions: empty region)
merged = [row.replace("b", "a").replace("B", "A") for row in rows]
rejects(head, merged, "a missing region is rejected")

# a disconnected region: swap one cell's letter to a far region
reg = []
for row in rows:
    reg += ["abcdefghi".index(ch.lower()) for ch in row]
far = None
for i in range(n * n):
    r, cc = divmod(i, n)
    if rows[r][cc].islower():
        k = reg[i]
        # find a cell of another region not touching any cell of region k
        for j in range(n * n):
            rj, cj = divmod(j, n)
            if reg[j] != k and rows[rj][cj].islower():
                trial = reg[:]
                trial[j] = k
                if not S.connected(n, trial, k):
                    far = (j, k)
                    break
    if far:
        break
if far:
    j, k = far
    rj, cj = divmod(j, n)
    row = list(rows[rj])
    row[cj] = "abcdefghi"[k]
    rejects(head, rows[:rj] + ["".join(row)] + rows[rj + 1:], "a disconnected region is rejected")

# an ambiguous sky: a valid answer on regions the prover cannot finish
amb_rows = ["Aabbb", "aaaBb", "cCddd", "cccdD", "eEeee"]
# two regions spanning everything symmetric: check it is either rejected or proved; it must never pass unproved
try:
    BP.check((1, 5, 0, "amb"), amb_rows)
    ok(False, "the hand-made sky with a made-up grade must be rejected")
except BP.Bad:
    ok(True, "a hand-made sky with a made-up grade is rejected")

# the whole build: grade drop and duplicate are rejected
tmp = tempfile.mkdtemp()
try:
    shutil.copytree(os.path.join(HERE, "puzzles"), os.path.join(tmp, "puzzles"))
    os.makedirs(os.path.join(tmp, "source"))
    total = BP.build(tmp)
    ok(total >= 200, f"the shipped set builds ({total} skies)")
    # duplicate: append the first dusk sky again at the end of dusk
    p = os.path.join(tmp, "puzzles", "dusk.txt")
    text = open(p).read()
    blocks = text.strip().split("\n\n")
    sky1 = [b for b in blocks if b.startswith("# 1 size")][0]
    last = blocks[-1]
    lastgrade = int(last.splitlines()[0].split()[-1])
    open(p, "w").write(text + "\n" + sky1.replace("# 1 size", "# 99 size") + "\n")
    try:
        BP.build(tmp)
        ok(False, "a grade drop or repeat must be rejected")
    except BP.Bad as e:
        ok("drops" in str(e) or "repeats" in str(e), "a repeated sky at the end is rejected (" + str(e)[:50] + ")")
finally:
    shutil.rmtree(tmp)

# the prover: every shipped sky round-trips and is unique by construction
skies = BP.parse(open(os.path.join(HERE, "puzzles", "dusk.txt")).read(), "dusk")
ok(all(BP.check(h, r)["res"].solved for h, r in skies), "every dusk sky is proved")

print(f"{passes} passed, {fails} failed")
sys.exit(1 if fails else 0)

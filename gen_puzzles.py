#!/usr/bin/env python3
"""gen_puzzles.py: the seeded generator that writes puzzles/*.txt.

For each sky: a random star placement (one per row and column, none touching),
regions grown outward from each star, then a hill climb that moves single
border cells between regions until starsolve.py proves the sky from its
regions alone. Each district keeps `count` skies picked from a larger pool,
spaced evenly by grade value (picking by rank left a cliff in KranKline).

Re-running replaces the content. The text files are what ships; build_puzzles.py
re-proves every one of them.
"""
import os
import random
import sys
from multiprocessing import Pool

import starsolve as S

HERE = os.path.dirname(os.path.abspath(__file__))

# district: name, size, count, seed, max tier
DISTRICTS = [
    ("dusk", 5, 24, 501, 3),
    ("evening", 6, 30, 602, 3),
    ("night", 7, 30, 703, 4),
    ("midnight", 8, 30, 804, 4),
    ("deep", 9, 30, 905, 4),
]
DAILY = [(6, 40, 1601), (7, 40, 1702), (8, 40, 1803)]
POOL = 6
LETTERS = "abcdefghi"


def random_solution(n, rng):
    cols = list(range(n))
    out = []

    def go(r, used):
        if r == n:
            return True
        opts = [c for c in cols if c not in used and (r == 0 or abs(c - out[-1]) >= 2)]
        rng.shuffle(opts)
        for c in opts:
            out.append(c)
            used.add(c)
            if go(r + 1, used):
                return True
            out.pop()
            used.discard(c)
        return False

    go(0, set())
    return out


def grow(n, sol, rng):
    reg = [-1] * (n * n)
    size = [1] * n
    for r in range(n):
        reg[r * n + sol[r]] = r
    left = n * n - n
    while left:
        # a random region grows: sizes come out uneven, and the small regions
        # are where a person (and the prover) gets the first foothold
        k = rng.randrange(n) if rng.random() < 0.7 else min(range(n), key=lambda q: size[q] + rng.random() * 4)
        if size[k] >= 100:
            continue
        frontier = []
        for i in range(n * n):
            if reg[i] == k:
                r, c = divmod(i, n)
                for rr, cc in ((r - 1, c), (r + 1, c), (r, c - 1), (r, c + 1)):
                    if 0 <= rr < n and 0 <= cc < n and reg[rr * n + cc] == -1:
                        frontier.append(rr * n + cc)
        if not frontier:
            size[k] += 100  # boxed in; let the others grow
            if all(sz >= 100 for sz in size):
                break
            continue
        j = rng.choice(frontier)
        reg[j] = k
        size[k] += 1
        left -= 1
    return reg


def progress(n, res):
    return sum(res.stars) * n * n + res.steps


def climb(n, sol, rng, max_tier, tries=600):
    starcells = {r * n + sol[r] for r in range(n)}
    reg = grow(n, sol, rng)
    res = S.solve(n, reg, max_tier)
    score = progress(n, res)
    for _ in range(tries):
        if res.solved:
            return reg, res
        i = rng.randrange(n * n)
        if i in starcells:
            continue
        r, c = divmod(i, n)
        opts = []
        for rr, cc in ((r - 1, c), (r + 1, c), (r, c - 1), (r, c + 1)):
            if 0 <= rr < n and 0 <= cc < n:
                k = reg[rr * n + cc]
                if k != reg[i]:
                    opts.append(k)
        if not opts:
            continue
        old = reg[i]
        reg[i] = rng.choice(opts)
        if not S.connected(n, reg, old):
            reg[i] = old
            continue
        r2 = S.solve(n, reg, max_tier)
        s2 = progress(n, r2)
        if s2 >= score:
            res, score = r2, s2
        else:
            reg[i] = old
    return None


def canon(n, reg):
    """a key equal for any rotation, mirror or relabelling of the same regions"""
    best = None
    grids = []
    g = [reg[r * n:(r + 1) * n] for r in range(n)]
    for _ in range(4):
        g = [list(row) for row in zip(*g[::-1])]
        grids.append(g)
        grids.append([row[::-1] for row in g])
    for gg in grids:
        lab, out = {}, []
        for row in gg:
            for k in row:
                if k not in lab:
                    lab[k] = len(lab)
                out.append(lab[k])
        t = tuple(out)
        if best is None or t < best:
            best = t
    return best


def one(args):
    n, seed, max_tier = args
    rng = random.Random(seed)
    for _ in range(40):
        sol = random_solution(n, rng)
        got = climb(n, sol, rng, max_tier)
        if got:
            reg, res = got
            return reg, sol, S.grade(n, res)
    return None


def make(n, count, seed, max_tier, pool):
    jobs = [(n, seed * 100000 + k, max_tier) for k in range(count * POOL)]
    found, keys = [], set()
    for got in pool.imap(one, jobs, chunksize=2):
        if not got:
            continue
        reg, sol, g = got
        key = canon(n, reg)
        if key in keys:
            continue
        keys.add(key)
        found.append((g, reg, sol))
    found.sort(key=lambda t: t[0])
    if len(found) < count:
        sys.exit(f"size {n}: only {len(found)} skies, wanted {count}")
    # spread the picks evenly across the grade range
    lo, hi = found[0][0], found[-1][0]
    picks, used = [], set()
    for k in range(count):
        target = lo + (hi - lo) * k / max(1, count - 1)
        j = min((j for j in range(len(found)) if j not in used), key=lambda j: abs(found[j][0] - target))
        used.add(j)
        picks.append(found[j])
    picks.sort(key=lambda t: t[0])
    return picks


def write(path, title, n, picks):
    with open(path, "w") as f:
        f.write(f"# KranKstar '{title}'. Generated by gen_puzzles.py; compiled and\n")
        f.write("# re-proved by build_puzzles.py. A letter is a region; an upper-case\n")
        f.write("# letter is where that region's star sits in the solution.\n\n")
        for k, (g, reg, sol) in enumerate(picks, 1):
            f.write(f"# {k} size {n} grade {g}\n")
            for r in range(n):
                row = ""
                for c in range(n):
                    ch = LETTERS[reg[r * n + c]]
                    row += ch.upper() if sol[r] == c else ch
                f.write(row + "\n")
            f.write("\n")


def main():
    os.makedirs(os.path.join(HERE, "puzzles"), exist_ok=True)
    with Pool() as pool:
        for name, n, count, seed, max_tier in DISTRICTS:
            picks = make(n, count, seed, max_tier, pool)
            write(os.path.join(HERE, "puzzles", name + ".txt"), name, n, picks)
            print(name, n, len(picks), "grades", picks[0][0], "..", picks[-1][0], flush=True)
        daily = []
        for n, count, seed in DAILY:
            daily += make(n, count, seed, 4, pool)
        daily.sort(key=lambda t: (t[0], len(t[1])))
        with open(os.path.join(HERE, "puzzles", "daily.txt"), "w") as f:
            f.write("# KranKstar daily skies, sorted by grade (the weekday picks a band).\n\n")
        # write mixed sizes in one file
        with open(os.path.join(HERE, "puzzles", "daily.txt"), "a") as f:
            for k, (g, reg, sol) in enumerate(daily, 1):
                n = int(round(len(reg) ** 0.5))
                f.write(f"# {k} size {n} grade {g}\n")
                for r in range(n):
                    f.write("".join((LETTERS[reg[r * n + c]].upper() if sol[r] == c else LETTERS[reg[r * n + c]]) for c in range(n)) + "\n")
                f.write("\n")
        print("daily", len(daily))


if __name__ == "__main__":
    main()

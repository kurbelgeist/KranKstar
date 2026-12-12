#!/usr/bin/env python3
"""starsolve.py: a Star Battle prover limited to deductions a person makes.

One star per row, per column and per region; no two stars touch, not even
corner to corner. Cells are row-major, 0-based: cell = r * n + c. A puzzle is
its region map `reg` (n*n ints, 0..n-1).

Tiers, cheapest first, run to a fixpoint:

  1 SINGLE  a row, column or region with one candidate left takes the star.
  2 POINT   a cell next to every candidate of a unit is out (any star there
            would touch it); a unit whose candidates all sit in one other
            row/column/region claims it, clearing the rest of that line.
  3 PAIR    two regions confined to two rows (or columns) clear the rest of
            those rows, and the reverse; and a cell whose star would leave
            some unit with no room is out (one step of "if it were here").
  4 GROUP   the same counting with three or more units.

Every step is sound, so finishing proves the solution is unique and that no
guessing was needed. The placement order is the hint order.
"""
from itertools import combinations
from collections import namedtuple

Result = namedtuple("Result", "solved stars order steps maxtier tiercount")


def units_of(n, reg):
    rows = [[r * n + c for c in range(n)] for r in range(n)]
    cols = [[r * n + c for r in range(n)] for c in range(n)]
    regs = [[] for _ in range(n)]
    for i, k in enumerate(reg):
        regs[k].append(i)
    return rows, cols, regs


def neighbours(n):
    out = []
    for i in range(n * n):
        r, c = divmod(i, n)
        s = set()
        for dr in (-1, 0, 1):
            for dc in (-1, 0, 1):
                if dr or dc:
                    rr, cc = r + dr, c + dc
                    if 0 <= rr < n and 0 <= cc < n:
                        s.add(rr * n + cc)
        out.append(s)
    return out


def solve(n, reg, stop_tier=4):
    rows, cols, regs = units_of(n, reg)
    nb = neighbours(n)
    units = rows + cols + regs
    # which unit indices each cell belongs to: row, col, region
    owner = [(i // n, n + i % n, 2 * n + reg[i]) for i in range(n * n)]
    cand = [True] * (n * n)
    star = [False] * (n * n)
    done = [False] * (3 * n)
    order, tiercount = [], [0, 0, 0, 0, 0]
    steps = 0
    pending_tier = 1
    maxtier = 0

    def place(cell):
        star[cell] = True
        for u in owner[cell]:
            done[u] = True
            for x in units[u]:
                if x != cell:
                    cand[x] = False
        for x in nb[cell]:
            cand[x] = False

    def cands(u):
        return [x for x in units[u] if cand[x] and not star[x]]

    def kills(cell, open_c):
        """would a star on cell leave some open unit with no candidate?"""
        gone = set(nb[cell])
        for u in owner[cell]:
            gone.update(units[u])
        mine = owner[cell]
        for u, c in open_c:
            if u in mine:
                continue
            for x in c:
                if x not in gone:
                    break
            else:
                return True
        return False

    def pigeon(k):
        # A-units (rows / cols / regions) whose candidates fit inside k B-units
        out = set()
        kinds = [(range(2 * n, 3 * n), 0), (range(2 * n, 3 * n), 1),
                 (range(0, n), 2), (range(n, 2 * n), 2), (range(0, n), 1), (range(n, 2 * n), 0)]
        for arange, bkind in kinds:
            open_a = [u for u in arange if not done[u]]
            cs = {u: cands(u) for u in open_a}
            for S in combinations(open_a, k):
                bs = set()
                for u in S:
                    for x in cs[u]:
                        bs.add(owner[x][bkind])
                    if len(bs) > k:
                        break
                if len(bs) != k:
                    continue
                inside = set()
                for u in S:
                    inside.update(cs[u])
                for b in bs:
                    for x in units[b]:
                        if cand[x] and not star[x] and x not in inside:
                            out.add(x)
                if out:
                    return out
        return out

    while True:
        if all(done):
            break
        # contradiction guard (cannot happen on a valid puzzle)
        for u in range(3 * n):
            if not done[u] and not cands(u):
                return Result(False, star, order, steps, maxtier, tiercount)
        # tier 1: singles
        placed = False
        for u in range(3 * n):
            if done[u]:
                continue
            c = cands(u)
            if len(c) == 1:
                place(c[0])
                order.append((c[0], pending_tier))
                maxtier = max(maxtier, pending_tier)
                tiercount[pending_tier] += 1
                pending_tier = 1
                steps += 1
                placed = True
                break
        if placed:
            continue
        elim = set()
        tier = 0
        # tier 2: pointing and claiming
        for u in range(3 * n):
            if done[u]:
                continue
            c = cands(u)
            common = None
            for x in c:
                common = set(nb[x]) if common is None else common & nb[x]
            for x in common or ():
                if cand[x] and not star[x] and x not in c:
                    elim.add(x)
            if not elim:
                for kind in range(3):
                    ws = {owner[x][kind] for x in c}
                    if len(ws) == 1:
                        w = ws.pop()
                        if w != u:
                            for x in units[w]:
                                if cand[x] and not star[x] and x not in c:
                                    elim.add(x)
                    if elim:
                        break
            if elim:
                tier = 2
                break
        if not elim and stop_tier >= 3:
            elim = pigeon(2)
            if not elim:
                open_c = [(u, cands(u)) for u in range(3 * n) if not done[u]]
                for x in range(n * n):
                    if cand[x] and not star[x] and kills(x, open_c):
                        elim.add(x)
                        break
            if elim:
                tier = 3
        if not elim and stop_tier >= 4:
            for k in range(3, n):
                elim = pigeon(k)
                if elim:
                    tier = 4
                    break
        if not elim:
            break
        for x in elim:
            cand[x] = False
        pending_tier = max(pending_tier, tier)
        steps += 1

    solved = all(done)
    return Result(solved, star, order, steps, maxtier, tiercount)


def grade(n, res):
    """difficulty: the hardest tier needed first, then how often it and the
    tier below it were needed, then the length of the proof"""
    tc = res.tiercount
    return res.maxtier * 100 + tc[4] * 12 + tc[3] * 6 + tc[2] * 2 + res.steps + n * 3


def check_solution(n, reg, rowcol):
    """rowcol[r] = column of row r's star. True if it is a valid Star Battle answer."""
    if sorted(rowcol) != list(range(n)):
        return False
    for r in range(1, n):
        if abs(rowcol[r] - rowcol[r - 1]) < 2:
            return False
    seen = set()
    for r in range(n):
        k = reg[r * n + rowcol[r]]
        if k in seen:
            return False
        seen.add(k)
    return True


def connected(n, reg, k):
    cells = [i for i in range(n * n) if reg[i] == k]
    if not cells:
        return False
    todo, seen = [cells[0]], {cells[0]}
    while todo:
        i = todo.pop()
        r, c = divmod(i, n)
        for rr, cc in ((r - 1, c), (r + 1, c), (r, c - 1), (r, c + 1)):
            if 0 <= rr < n and 0 <= cc < n:
                j = rr * n + cc
                if j not in seen and reg[j] == k:
                    seen.add(j)
                    todo.append(j)
    return len(seen) == len(cells)

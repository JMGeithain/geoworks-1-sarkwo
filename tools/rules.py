"""Sarkwo rules (reference for tools/solver.c, the tests and app/sarkwo.nasm).

Points are numbered row by row (index = y * width + x); links[p] is a bit set:
1 right, 2 up, 4 left, 8 down. A push in direction D moves all balls at the
same time, one point per tick, each as far as it can:

* A ball rolls straight on in direction D only, it never turns round a
  corner. It stops where the line does not go on in direction D (corner,
  junction without that line, end of a dead end).
* It stops before a ball that has stopped (balls in front hold back the ones
  behind them); a ball may follow a ball that is still rolling. A ball held
  back at a corner or crossing can take another direction with the next push.
  The checks (also: a ball coming towards it, two balls wanting the same
  point - the lower number goes first) repeat until nothing changes.

A push counts as one move when at least one ball moved.
Copyright 2026 Johannes Möller, Syhra - Apache License 2.0"""

BIT = (1, 2, 4, 8)


def delta(d, w):
    return (1, -w, -1, w)[d]


def push(links, w, pos, D, trace=None):
    """Returns the new positions (tuple); trace collects every tick."""
    pos = list(pos)
    n = len(pos)
    head = [D] * n
    moving = [bool(links[p] & BIT[D]) for p in pos]
    seen = [{p} for p in pos]
    while True:
        want = [None] * n
        wdir = [None] * n
        for i in range(n):
            if not moving[i]:
                continue
            p, h = pos[i], head[i]
            back = h ^ 2
            ch = None
            if links[p] & BIT[D]:
                ch = D
            if ch is None:
                moving[i] = False
                continue
            q = p + delta(ch, w)
            if q in seen[i]:
                moving[i] = False
                continue
            want[i], wdir[i] = q, ch
        changed = True
        while changed:
            changed = False
            for i in range(n):
                if not moving[i]:
                    continue
                q = want[i]
                blocked = False
                for j in range(n):
                    if j != i and pos[j] == q and (not moving[j] or want[j] == pos[i]):
                        blocked = True
                for k in range(i):
                    if moving[k] and want[k] == q:
                        blocked = True
                if blocked:
                    moving[i] = False
                    changed = True
        if not any(moving):
            return tuple(pos)
        for i in range(n):
            if moving[i]:
                pos[i] = want[i]
                head[i] = wdir[i]
                seen[i].add(want[i])
        if trace is not None:
            trace.append(tuple(pos))


def solve(links, w, start, goal):
    """Shortest list of pushes from start to goal (None if unsolvable)."""
    from collections import deque
    start, goal = tuple(start), tuple(goal)
    prev = {start: None}
    q = deque([start])
    while q:
        s = q.popleft()
        if s == goal:
            out = []
            while prev[s]:
                s, d = prev[s]
                out.append(d)
            return out[::-1]
        for d in range(4):
            t = push(links, w, s, d)
            if t != s and t not in prev:
                prev[t] = (s, d)
                q.append(t)
    return None


def links_from_segs(segs, w, h):
    links = [0] * (w * h)
    for x1, y1, x2, y2 in segs:
        if x2 > x1: d, n = 0, x2 - x1
        elif x2 < x1: d, n = 2, x1 - x2
        elif y2 > y1: d, n = 3, y2 - y1
        else: d, n = 1, y1 - y2
        p = y1 * w + x1
        for _ in range(n):
            links[p] |= BIT[d]
            p += delta(d, w)
            links[p] |= BIT[d ^ 2]
    return links

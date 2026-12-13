#!/usr/bin/env python3
"""Builds app/levels.inc: the 80 Sarkwo levels.

A level is a track of straight horizontal and vertical segments on a grid
of points. Balls sit on points and slide along the track; every ball has a
target point of its own colour. A move takes one ball to any point it can
reach without passing another ball. Levels 1-6 are drawn by hand (after the
first levels of SARKWO on the iPad), levels 7-80 are generated: a random
lattice of junctions with lines between them and dead ends, targets mostly at
the dead ends, and the start position is searched backwards from the goal
with tools/solver.c, so every level is solvable and its minimal number of
moves (par) is known.

Level record (bytes): width, height, number of segments, segments
(x1, y1, x2, y2), number of balls, balls (x, y, colour), targets (x, y) in
the same order as the balls, par.
Copyright 2026 Johannes Möller, Syhra - Apache License 2.0"""
import os, random, subprocess, sys
from collections import deque

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, '..')
SOLVER = os.environ.get('SARKWO_SOLVER', os.path.join(ROOT, 'out', 'solver'))
MAXW, MAXH, MAXPTS = 13, 10, 60
RED, YELLOW, BLUE, GREEN, PINK, ORANGE = range(6)

HAND = [
    # 1: one ball, one line
    dict(segs=[(0, 0, 0, 4)], balls=[(0, 3, RED)], targets=[(0, 0)]),
    # 2: three lines (iPad level 2)
    dict(segs=[(0, 2, 0, 4), (2, 1, 2, 4), (4, 0, 4, 4)],
         balls=[(0, 3, ORANGE), (2, 3, YELLOW), (4, 3, BLUE)],
         targets=[(0, 2), (2, 1), (4, 0)]),
    # 3: make way into the side track
    dict(segs=[(0, 2, 6, 2), (3, 0, 3, 2)],
         balls=[(1, 2, RED), (5, 2, BLUE)], targets=[(6, 2), (0, 2)]),
    # 4: two crossings (iPad level 4)
    dict(segs=[(0, 3, 6, 3), (2, 0, 2, 6), (4, 0, 4, 6), (2, 6, 4, 6)],
         balls=[(1, 3, BLUE), (4, 1, PINK)], targets=[(6, 3), (2, 0)]),
    # 5: the flag (iPad level 6)
    dict(segs=[(0, 0, 2, 0), (2, 0, 2, 2), (2, 2, 4, 2), (4, 0, 4, 5),
               (3, 0, 4, 0), (0, 0, 0, 8), (0, 5, 4, 5)],
         balls=[(4, 3, PINK), (0, 6, ORANGE)], targets=[(0, 8), (3, 0)]),
    # 6: swap on the loop (iPad level 7)
    dict(segs=[(0, 0, 4, 0), (4, 0, 4, 3), (0, 1, 6, 1), (6, 0, 6, 3),
               (4, 3, 6, 3)],
         balls=[(2, 0, GREEN), (1, 1, YELLOW)], targets=[(0, 1), (0, 0)]),
]


def points_and_adj(segs):
    adj = {}
    def link(a, b):
        adj.setdefault(a, set()).add(b)
        adj.setdefault(b, set()).add(a)
    for x1, y1, x2, y2 in segs:
        assert x1 == x2 or y1 == y2, 'segment not straight'
        dx = (x2 > x1) - (x2 < x1); dy = (y2 > y1) - (y2 < y1)
        x, y = x1, y1
        adj.setdefault((x, y), set())
        while (x, y) != (x2, y2):
            link((x, y), (x + dx, y + dy)); x += dx; y += dy
    return adj


def solve(adj, start, goal):
    """Minimal number of moves (Python BFS, for the small hand-made levels)."""
    start, goal = tuple(start), tuple(goal)
    seen = {start: 0}; q = deque([start])
    while q:
        s = q.popleft()
        if s == goal:
            return seen[s]
        occ = set(s)
        for b, home in enumerate(s):
            st, vis = [home], {home}
            while st:
                v = st.pop()
                for w in adj[v]:
                    if w in vis or w in occ: continue
                    vis.add(w); st.append(w)
                    t = s[:b] + (w,) + s[b + 1:]
                    if t not in seen:
                        seen[t] = seen[s] + 1; q.append(t)
    return None


def run_solver(adj, goal, want, seed):
    pts = sorted(adj)
    ix = {p: i for i, p in enumerate(pts)}
    lines = ['%d %d' % (len(pts), len(goal))]
    for p in pts:
        lines.append(' '.join(map(str, [len(adj[p])] + [ix[q] for q in sorted(adj[p])])))
    lines.append(' '.join(str(ix[g]) for g in goal))
    lines.append('%d %d' % (want, seed))
    out = subprocess.run([SOLVER], input='\n'.join(lines) + '\n', capture_output=True,
                         text=True, check=True).stdout.split()
    maxd, d = int(out[0]), int(out[1])
    return maxd, d, [pts[int(i)] for i in out[2:]]


def tree_track(rng, nseg, loops, W=13, H=10):
    """Random segments hung onto each other (a tree with corridors and dead
    ends, no two lines touching), then a few lines closing loops."""
    pts={}
    segs=[]
    def pts_of(s):
        x1,y1,x2,y2=s; dx=(x2>x1)-(x2<x1); dy=(y2>y1)-(y2<y1)
        out=[(x1,y1)]
        while out[-1]!=(x2,y2): out.append((out[-1][0]+dx,out[-1][1]+dy))
        return out
    x=rng.randint(2,W-3); y=rng.randint(2,H-3)
    tries=0
    occupied=set()
    # first segment
    while not segs:
        d=rng.choice([(1,0),(0,1)]); L=rng.randint(2,4)
        s=(x,y,x+d[0]*L,y+d[1]*L)
        if s[2]<W and s[3]<H: segs.append(s); occupied.update(pts_of(s))
    while len(segs)<nseg and tries<2000:
        tries+=1
        ax,ay=rng.choice(sorted(occupied))
        dx,dy=rng.choice([(1,0),(-1,0),(0,1),(0,-1)])
        L=rng.randint(1,4)
        s=(ax,ay,ax+dx*L,ay+dy*L)
        if not(0<=s[2]<W and 0<=s[3]<H): continue
        new=pts_of(s)[1:]
        ok=True
        for (px,py) in new:
            if (px,py) in occupied: ok=False;break
            # no touching neighbours except along the segment
            for ex,ey in ((1,0),(-1,0),(0,1),(0,-1)):
                q=(px+ex,py+ey)
                if q in occupied and q!=(ax,ay) and q not in new: ok=False
        if not ok: continue
        segs.append(s); occupied.update(new)
    # loops: connect two occupied points on the same line with free path between
    for _ in range(loops):
        for t in range(200):
            a=rng.choice(sorted(occupied)); dx,dy=rng.choice([(1,0),(0,1)])
            L=rng.randint(2,4); b=(a[0]+dx*L,a[1]+dy*L)
            if b not in occupied: continue
            mid=[(a[0]+dx*i,a[1]+dy*i) for i in range(1,L)]
            if any(m in occupied for m in mid): continue
            adj=points_and_adj(segs)
            if b in adj[a]: continue
            segs.append((a[0],a[1],b[0],b[1])); occupied.update(mid); break
    xs=[v for s in segs for v in (s[0],s[2])]; ys=[v for s in segs for v in (s[1],s[3])]
    ox,oy=min(xs),min(ys)
    return [(a-ox,b-oy,c-ox,d-oy) for a,b,c,d in segs]

def candidate(rng, nseg, loops, k):
    segs = tree_track(rng, nseg, loops)
    adj = points_and_adj(segs)
    if len(adj) > (MAXPTS if k < 5 else 30):
        return None
    ends = [p for p in adj if len(adj[p]) == 1]
    rng.shuffle(ends)
    goal = []
    for e in ends:                  # targets at dead ends and just before them
        if len(goal) < k: goal.append(e)
        nb = next(iter(adj[e]))
        if len(goal) < k and len(adj[nb]) == 2 and nb not in goal and rng.random() < 0.5:
            goal.append(nb)
    others = [p for p in adj if p not in goal]
    rng.shuffle(others)
    return segs, adj, (goal + others)[:k]


# (first level, balls, segments, loops, wanted par)
PLAN = [(7, 2, (4, 5), (0, 1), 3), (11, 2, (4, 5), (0, 0), 4),
        (15, 3, (5, 6), (0, 1), 5), (21, 3, (5, 6), (0, 0), 6),
        (27, 3, (5, 6), (0, 0), 7), (33, 3, (5, 5), (0, 0), 8),
        (39, 4, (6, 7), (0, 1), 8), (45, 4, (6, 7), (0, 1), 9),
        (51, 4, (6, 7), (0, 0), 10), (57, 4, (6, 6), (0, 0), 11),
        (63, 4, (6, 6), (0, 0), 12), (69, 5, (6, 7), (0, 1), 10),
        (74, 5, (6, 7), (0, 0), 12), (78, 4, (6, 6), (0, 0), 14)]


def generate(n, rng):
    plan = [p for p in PLAN if p[0] <= n][-1]
    _, k, (s0, s1), (l0, l1), want = plan
    best = None
    for attempt in range(60 if k < 5 else 12):
        c = candidate(rng, rng.randint(s0, s1), rng.randint(l0, l1), k)
        if not c: continue
        segs, adj, goal = c
        maxd, d, start = run_solver(adj, goal, want, rng.randrange(1 << 30))
        score = (min(d, want), -abs(len(adj) - 18))
        if best is None or score > best[0]:
            best = (score, segs, goal, start, d)
        if d >= want and attempt >= 3:
            break
    _, segs, goal, start, d = best
    cols = rng.sample(range(6), k)
    return dict(segs=segs, balls=[(x, y, c) for (x, y), c in zip(start, cols)],
                targets=list(goal), par=d)


def main():
    rng = random.Random(20261214)
    levels = []
    for i, lv in enumerate(HAND):
        adj = points_and_adj(lv['segs'])
        par = solve(adj, [(x, y) for x, y, c in lv['balls']], lv['targets'])
        assert par, 'hand level %d not solvable' % (i + 1)
        levels.append(dict(lv, par=par))
    for n in range(len(HAND) + 1, 81):
        levels.append(generate(n, rng))
        print('.', end='', file=sys.stderr, flush=True)
    out = ['; Generated by tools/gen_levels.py - do not edit.',
           '%%if NLEVELS != %d' % len(levels), '%error NLEVELS in sarkwo.nasm', '%endif',
           'level_tab:']
    out += [' dw lv%d' % (i + 1) for i in range(len(levels))]
    for i, lv in enumerate(levels):
        segs = lv['segs']
        w = max(max(s[0], s[2]) for s in segs) + 1
        h = max(max(s[1], s[3]) for s in segs) + 1
        assert w <= MAXW and h <= MAXH
        b = [w, h, len(segs)]
        for s in segs: b += list(s)
        b.append(len(lv['balls']))
        for x, y, c in lv['balls']: b += [x, y, c]
        for x, y in lv['targets']: b += [x, y]
        b.append(lv['par'])
        out.append('lv%d: db %s  ; %dx%d, %d balls, par %d' % (
            i + 1, ','.join(map(str, b)), w, h, len(lv['balls']), lv['par']))
        print('level %2d: %2dx%2d %2d points %d balls par %2d' % (
            i + 1, w, h, len(points_and_adj(segs)), len(lv['balls']), lv['par']), file=sys.stderr)
    open(os.path.join(ROOT, 'app', 'levels.inc'), 'w').write('\n'.join(out) + '\n')


if __name__ == '__main__':
    main()

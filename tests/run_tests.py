# Usage (see README): python3 tests/run_tests.py sk.bin sk.map outdir
# Runs the game routines of sarkwo.nasm in an 8086 emulator: every level is
# read and checked against the level data, the optimal solution is played
# through (moves = par, level solved), undo and the arrow keys are tested and
# a few boards are rendered as PNG.
import os, sys
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'emu.py')).read())
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools'))
from collections import deque
OUT = sys.argv[3]
os.makedirs(OUT, exist_ok=True)
mu.mem_write(0x3000 * 16 + 0xAE, (1).to_bytes(2, 'little'))   # V_WIN = 1


def ww(name, v): mu.mem_write(CS * 16 + sym[name], v.to_bytes(2, 'little'))
def run(name, ax=0):
    mu.reg_write(UC_X86_REG_BP, 0x55); call(name, ax)
def arr(name, n): return [b(name, i) for i in range(n)]


def state():
    C, R, n = b('cols'), b('rows'), b('nballs')
    return dict(C=C, R=R, n=n, links=arr('links', C * R), bpos=arr('bpos', n),
                tpos=arr('tpos', n), occ=arr('occ', C * R), tgt=arr('tgt', C * R))


DEL = lambda C: [(1, 1), (2, -C), (4, -1), (8, C)]


def solve(st):
    """Optimal sequence of (ball, point) moves, BFS on the emulator's links."""
    links, C = st['links'], st['C']
    start, goal = tuple(st['bpos']), tuple(st['tpos'])
    prev = {start: None}; q = deque([start])
    while q:
        s = q.popleft()
        if s == goal: break
        occ = set(s)
        for bi, home in enumerate(s):
            seen = {home}; stack = [home]
            while stack:
                v = stack.pop()
                for bit, d in DEL(C):
                    if links[v] & bit:
                        w = v + d
                        if w in seen or w in occ: continue
                        seen.add(w); stack.append(w)
                        t = s[:bi] + (w,) + s[bi + 1:]
                        if t not in prev:
                            prev[t] = (s, bi, w); q.append(t)
    path = []; s = goal
    while prev[s]:
        s0, bi, w = prev[s]; path.append((bi, w)); s = s0
    return path[::-1]


def render(path, scale=1):
    img = Image.new('RGB', (640, 360), 'white'); d = ImageDraw.Draw(img)
    area = text = 0
    for addr, r in calls:
        if addr == 355: area = r['ax'] & 0xff
        elif addr == 359: text = r['ax'] & 0xff
        elif addr == 336:
            x0, y0, x1, y1 = r['ax'], r['bx'], r['cx'], r['dx']
            if x1 > x0 and y1 > y0:
                d.rectangle([x0, y0, x1 - 1, y1 - 1], fill=PAL[area])
        elif addr == 330:
            d.text((r['ax'], r['bx']), r['text'], fill=PAL[text])
    img.save(path)


import gen_levels
levels_src = open(os.path.join(os.path.dirname(BIN) or '.', 'levels.inc')).read() \
    if os.path.exists(os.path.join(os.path.dirname(BIN) or '.', 'levels.inc')) else None
N = 80
ww('maxlevel', N)
solved = 0
for lv in range(1, N + 1):
    ww('level', lv); run('start_level')
    st = state(); C = st['C']
    # links symmetric, balls and targets on the track
    for p, l in enumerate(st['links']):
        for bit, dd in DEL(C):
            if l & bit:
                q = p + dd
                assert 0 <= q < C * st['R'], (lv, p)
                assert st['links'][q] & {1: 4, 2: 8, 4: 1, 8: 2}[bit], (lv, p, bit)
    for i in range(st['n']):
        assert st['links'][st['bpos'][i]] and st['links'][st['tpos'][i]], lv
        assert st['occ'][st['bpos'][i]] == i + 1 and st['tgt'][st['tpos'][i]] == i + 1
    par = b('par')
    assert w('pitch') <= 48 and w('bx0') >= 16 and w('by0') >= 44, lv
    assert w('bx0') + w('boardw') <= 376 and w('by0') + w('boardh') <= 344, lv
    if st['n'] <= 4:
        sol = solve(st)
        assert len(sol) == par, (lv, len(sol), par)
        for bi, pt in sol:
            run('select_ball', bi)
            assert b('sel') == bi
            setb('mt', pt); run('roll_to')
            assert b('bpos', bi) == pt, (lv, bi, pt)
        assert b('won') == 1 and w('moves') == par, (lv, b('won'), w('moves'))
        assert b('best', lv - 1) == par
        solved += 1
print('levels read and checked: %d, solved optimally in the emulator: %d' % (N, solved))

# unlocking: after solving level 3 from scratch, level 4 is open
ww('maxlevel', 3); ww('level', 3); run('start_level')
for bi, pt in solve(state()):
    run('select_ball', bi); setb('mt', pt); run('roll_to')
assert w('maxlevel') == 4

# blocked way: in level 3 the red ball cannot pass the blue one
ww('level', 3); run('start_level')
st = state(); red, blue = st['bpos']
setb('mt', blue + 1); run('roll_to')
assert b('bpos', 0) == red and w('moves') == 0, 'rolled through a ball'

# same ball twice in a row = one move; undo takes the whole move back
ww('level', 6); run('start_level')
st = state(); p0 = st['bpos'][0]
run('key_step', 0)                  # green right
run('key_step', 0)
assert b('bpos', 0) == p0 + 2 and w('moves') == 1
run('select_ball', 1); run('key_step', 2)   # yellow left
assert w('moves') == 2
run('undo'); assert w('moves') == 1 and b('bpos', 1) == st['bpos'][1] and b('sel') == 1
run('undo'); assert w('moves') == 0 and b('bpos', 0) == p0
run('undo'); assert w('moves') == 0
# arrow key into a place without a line does nothing
run('select_ball', 0); run('key_step', 3)   # green down: no line at (2,0)
assert b('bpos', 0) == p0 and w('moves') == 0
print('blocking, move counting, undo and arrow keys: ok')

# pictures
for lv in (2, 4, 5, 6, 12, 33, 57, 80):
    ww('level', lv); run('start_level')
    calls.clear(); run('paint'); render(os.path.join(OUT, 'level%02d.png' % lv))
ww('level', 6); run('start_level')
for bi, pt in solve(state()):
    run('select_ball', bi); setb('mt', pt); run('roll_to')
calls.clear(); run('paint'); render(os.path.join(OUT, 'level06_solved.png'))
print('pictures in', OUT)

# Usage (see README): python3 tests/run_tests.py sk.bin sk.map outdir
# Runs the game routines of sarkwo.nasm in an 8086 emulator:
#  - every level is read and checked against the level data,
#  - random pushes are compared with the reference rules (tools/rules.py),
#  - the shortest solution of every level is played (moves = par, solved),
#  - undo and unlocking are tested and a few boards are drawn as PNG.
import os, sys, random, time
HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, 'emu.py')).read())
sys.path.insert(0, os.path.join(HERE, '..', 'tools'))
import rules
OUT = sys.argv[3]
os.makedirs(OUT, exist_ok=True)
mu.mem_write(0x3000 * 16 + 0xAE, (1).to_bytes(2, 'little'))   # V_WIN = 1


def ww(name, v): mu.mem_write(CS * 16 + sym[name], v.to_bytes(2, 'little'))
def run(name, ax=0):
    mu.reg_write(UC_X86_REG_BP, 0x55); call(name, ax)
def arr(name, n): return [b(name, i) for i in range(n)]
def bpos(): return tuple(arr('bpos', b('nballs')))


def render(path):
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


N = 80
src = open(os.path.join(HERE, '..', 'app', 'levels.inc')).read().splitlines()
data = {}
for line in src:
    if line.startswith('lv'):
        name, rest = line.split(':', 1)
        data[int(name[2:])] = [int(v) for v in rest.split(';')[0].replace('db', '').split(',')]
ww('maxlevel', N)
rng = random.Random(1)
t0 = time.time()
for lv in range(1, N + 1):
    ww('level', lv); run('start_level')
    d = data[lv]; W_, H_, ns = d[0], d[1], d[2]
    segs = [tuple(d[3 + 4 * i:7 + 4 * i]) for i in range(ns)]
    links = rules.links_from_segs(segs, W_, H_)
    assert b('cols') == W_ and b('rows') == H_
    assert arr('links', W_ * H_) == links, lv
    start, par = bpos(), b('par')
    goal = tuple(arr('tpos', len(start)))
    assert w('pitch') <= 48 and w('bx0') >= 16 and w('by0') >= 44, lv
    assert w('bx0') + w('boardw') <= 376 and w('by0') + w('boardh') <= 344, lv
    # random pushes: emulator == rules
    for _ in range(12):
        D = rng.randrange(4)
        exp = rules.push(links, W_, bpos(), D)
        if b('won'): break
        run('push_dir', D)
        assert bpos() == exp, (lv, D, bpos(), exp)
        occ = arr('occ', W_ * H_)
        assert all(occ[p] == i + 1 for i, p in enumerate(bpos())) and sum(1 for v in occ if v) == len(exp)
    # the shortest solution
    run('start_level')
    sol = rules.solve(links, W_, start, goal)
    assert sol is not None and len(sol) == par, (lv, sol, par)
    for D in sol:
        exp = rules.push(links, W_, bpos(), D)
        run('push_dir', D)
        assert bpos() == exp, (lv, D)
    assert b('won') == 1 and w('moves') == par and b('best', lv - 1) == par, lv
print('80 levels: data, %d random pushes compared with the rules, optimal solutions played (%.0fs)'
      % (80 * 12, time.time() - t0))

# undo: back to the start position, move counter goes down
ww('level', 40); run('start_level')
p0 = bpos(); hist = [p0]
for D in (0, 1, 2, 3, 0, 1):
    run('push_dir', D)
    if bpos() != hist[-1]: hist.append(bpos())
assert w('moves') == len(hist) - 1
while len(hist) > 1:
    run('undo'); hist.pop()
    assert bpos() == hist[-1] and w('moves') == len(hist) - 1
run('undo'); assert bpos() == p0 and w('moves') == 0
# a push that moves nothing is not counted
for D in range(4):
    if rules.push(rules.links_from_segs([tuple(data[40][3+4*i:7+4*i]) for i in range(data[40][2])],
                  data[40][0], data[40][1]), data[40][0], p0, D) == p0:
        run('push_dir', D); assert w('moves') == 0
# unlocking
ww('maxlevel', 3); ww('level', 3); run('start_level')
d = data[3]; L = rules.links_from_segs([tuple(d[3+4*i:7+4*i]) for i in range(d[2])], d[0], d[1])
for D in rules.solve(L, d[0], bpos(), tuple(arr('tpos', b('nballs')))):
    run('push_dir', D)
assert w('maxlevel') == 4
print('undo, not counted pushes and unlocking: ok')

for lv in (2, 5, 6, 12, 33, 57, 80):
    ww('level', lv); run('start_level')
    calls.clear(); run('paint'); render(os.path.join(OUT, 'level%02d.png' % lv))
ww('level', 6); run('start_level')
d = data[6]; L = rules.links_from_segs([tuple(d[3+4*i:7+4*i]) for i in range(d[2])], d[0], d[1])
for D in rules.solve(L, d[0], bpos(), tuple(arr('tpos', b('nballs')))):
    run('push_dir', D)
calls.clear(); run('paint'); render(os.path.join(OUT, 'level06_solved.png'))
print('pictures in', OUT)

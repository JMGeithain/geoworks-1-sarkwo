"""Runs routines of sarkwo.nasm in an 8086 emulator and renders the drawing calls."""
import sys, re, random
from unicorn import *
from unicorn.x86_const import *
from PIL import Image, ImageDraw

BIN, MAP = sys.argv[1], sys.argv[2]
code = open(BIN, 'rb').read()
sym = {}
for line in open(MAP):
    m = re.match(r'\s+([0-9A-F]+)\s+([0-9A-F]+)\s+(\S+)$', line)
    if m:
        sym[m.group(3)] = int(m.group(1), 16)

CS = 0x1000
PAL = [(0,0,0),(0,0,170),(0,170,0),(0,170,170),(170,0,0),(170,0,170),(170,85,0),(170,170,170),
       (85,85,85),(85,85,255),(85,255,85),(85,255,255),(255,85,85),(255,85,255),(255,255,85),(255,255,255)]

mu = Uc(UC_ARCH_X86, UC_MODE_16)
mu.mem_map(0, 0x40000)
mu.mem_write(0, b'\xcb' * 0x200)          # retf for every kernel ordinal
mu.mem_write(CS * 16, code)
mu.mem_write(CS * 16 + 0xFFF0, b'\xf4')
calls = []

def hook(uc, addr, size, ud):
    if addr < 0x200:
        r = {n: uc.reg_read(getattr(sys.modules['unicorn.x86_const'], 'UC_X86_REG_' + n.upper()))
             for n in ('ax', 'bx', 'cx', 'dx', 'si', 'ds')}
        if addr == 330:
            r['text'] = bytes(uc.mem_read(r['ds']*16 + r['si'], r['cx'])).decode('mac_roman')
        calls.append((addr, r))
mu.hook_add(UC_HOOK_CODE, hook, begin=0, end=0x1ff)

def b(name, off=0): return mu.mem_read(CS*16 + sym[name] + off, 1)[0]
def w(name): return int.from_bytes(mu.mem_read(CS*16 + sym[name], 2), 'little')
def setb(name, v): mu.mem_write(CS*16 + sym[name], bytes([v]))

def call(name, ax=0, tick=None):
    mu.mem_write(0x46c, (tick if tick is not None else random.randrange(65536)).to_bytes(2, 'little'))
    mu.reg_write(UC_X86_REG_CS, CS); mu.reg_write(UC_X86_REG_DS, 0x3000)
    mu.reg_write(UC_X86_REG_ES, 0x3000); mu.reg_write(UC_X86_REG_SS, 0x2000)
    mu.reg_write(UC_X86_REG_SP, 0xFFF0); mu.mem_write(0x2000*16 + 0xFFF0, (0xFFF0).to_bytes(2, 'little'))
    mu.reg_write(UC_X86_REG_AX, ax)
    mu.emu_start(CS*16 + sym[name], CS*16 + 0xFFF0, count=50_000_000)

def tiles(arr='tiles'):
    n = w('nn'); return [b(arr, i) for i in range(n)]

def check_tree():
    N = b('gsize'); t = tiles('sol')
    edges = 0
    for i, v in enumerate(t):
        r, c = divmod(i, N)
        assert v & 15, 'empty tile'
        assert bin(v & 15).count('1') <= 3, 'cross tile'
        if v & 1: assert c < N-1 and t[i+1] & 4; edges += 1
        if v & 8: assert r < N-1 and t[i+N] & 2; edges += 1
        if v & 4: assert c > 0 and t[i-1] & 1
        if v & 2: assert r > 0 and t[i-N] & 8
    assert edges == N*N - 1, edges
    return True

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

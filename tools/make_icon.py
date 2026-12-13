#!/usr/bin/env python3
"""Draws icon/icon_sarkwo.pcx (64 x 40, 8-bit PCX): a Sarkwo track with two
balls and their target dots on light cyan (after level 4 of the iPad game).
Index 0 is transparent for build_icon.py; the other indices use GEOS
colours. Copyright 2026 Johannes Möller, Syhra - Apache License 2.0"""
from pathlib import Path
import struct

W, H = 64, 40
T, BLACK, DGREY, LCYAN, LRED, RED, LBLUE, BLUE, WHITE = range(9)
PAL = {BLACK: (0, 0, 0), DGREY: (85, 85, 85), LCYAN: (85, 255, 255),
       LRED: (255, 85, 85), RED: (170, 0, 0), LBLUE: (85, 85, 255),
       BLUE: (0, 0, 170), WHITE: (255, 255, 255)}
img = [[T] * W for _ in range(H)]


def rect(x0, y0, x1, y1, c):
    for y in range(max(0, y0), min(H, y1)):
        for x in range(max(0, x0), min(W, x1)):
            img[y][x] = c


def disc(cx, cy, r, c):
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r * r + r and 0 <= x < W and 0 <= y < H:
                img[y][x] = c


rect(0, 0, W, H, LCYAN)
rect(0, 0, W, 1, DGREY); rect(0, H - 1, W, H, DGREY)
rect(0, 0, 1, H, DGREY); rect(W - 1, 0, W, H, DGREY)
# track: one line across, two lines down, joined at the bottom
rect(6, 19, 58, 21, DGREY)
rect(19, 6, 21, 34, DGREY)
rect(43, 6, 45, 34, DGREY)
rect(19, 33, 45, 35, DGREY)
for x, y in ((6, 20), (20, 20), (44, 20), (44, 6), (20, 34), (44, 34)):
    disc(x, y, 2, DGREY)
# targets
disc(58, 20, 3, RED); disc(58, 20, 2, LRED)
disc(20, 6, 3, BLUE); disc(20, 6, 2, LBLUE)
# balls
disc(12, 20, 6, BLACK); disc(12, 20, 5, LRED); disc(12, 20, 2, RED)
disc(44, 13, 6, BLACK); disc(44, 13, 5, LBLUE); disc(44, 13, 2, BLUE)


def rle(row):
    out, i = bytearray(), 0
    while i < len(row):
        n = 1
        while i + n < len(row) and row[i + n] == row[i] and n < 63:
            n += 1
        if n > 1 or row[i] >= 0xC0:
            out += bytes((0xC0 | n, row[i]))
        else:
            out.append(row[i])
        i += n
    return out


hdr = struct.pack('<BBBBHHHHHH', 10, 5, 1, 8, 0, 0, W - 1, H - 1, 72, 72)
hdr += b'\0' * 48 + bytes((0, 1)) + struct.pack('<HH', W, 1) + b'\0' * 58
data = b''.join(rle(r) for r in img)
pal = bytearray(768)
for i, rgb in PAL.items():
    pal[3 * i:3 * i + 3] = bytes(rgb)
out = Path(__file__).resolve().parent.parent / 'icon' / 'icon_sarkwo.pcx'
out.write_bytes(hdr + data + b'\x0c' + pal)
print(out)

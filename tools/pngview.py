#!/usr/bin/env python3
"""Decode a PNG (no deps) and print a coarse ASCII colour map plus region boxes."""
import struct, sys, zlib


def read_png(path):
    d = open(path, 'rb').read()
    assert d[:8] == b'\x89PNG\r\n\x1a\n'
    pos = 8
    w = h = bd = ct = None
    idat = b''
    while pos < len(d):
        ln = struct.unpack('>I', d[pos:pos + 4])[0]
        typ = d[pos + 4:pos + 8]
        data = d[pos + 8:pos + 8 + ln]
        if typ == b'IHDR':
            w, h, bd, ct = struct.unpack('>IIBB', data[:10])
        elif typ == b'IDAT':
            idat += data
        elif typ == b'IEND':
            break
        pos += 12 + ln
    raw = zlib.decompress(idat)
    ch = {0: 1, 2: 3, 4: 2, 6: 4}[ct]
    stride = w * ch
    out = bytearray(h * stride)
    prev = bytearray(stride)
    p = 0
    for y in range(h):
        ft = raw[p]
        p += 1
        line = bytearray(raw[p:p + stride])
        p += stride
        if ft == 1:
            for i in range(ch, stride):
                line[i] = (line[i] + line[i - ch]) & 0xFF
        elif ft == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif ft == 3:
            for i in range(stride):
                a = line[i - ch] if i >= ch else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 0xFF
        elif ft == 4:
            for i in range(stride):
                a = line[i - ch] if i >= ch else 0
                b = prev[i]
                c = prev[i - ch] if i >= ch else 0
                pp = a + b - c
                pa, pb, pc = abs(pp - a), abs(pp - b), abs(pp - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 0xFF
        out[y * stride:(y + 1) * stride] = line
        prev = line
    return w, h, ch, out


def px(w, h, ch, buf, x, y):
    i = (y * w + x) * ch
    return buf[i], buf[i + 1] if ch > 2 else buf[i], buf[i + 2] if ch > 2 else buf[i]


def classify(r, g, b):
    if r > 200 and g > 200 and b > 200:
        return '.'          # white
    if r < 40 and g < 40 and b < 40:
        return ' '          # black
    if b > 120 and r < 100 and g < 100:
        return 'B'          # blue
    if r > 120 and g < 100 and b < 100:
        return 'R'
    if r > 150 and g > 150 and b < 100:
        return 'Y'
    if g > 100 and r < 100 and b < 100:
        return 'G'
    if r > 100 and b > 100 and g < 90:
        return 'M'
    return '?'


if __name__ == '__main__':
    path = sys.argv[1]
    cw = int(sys.argv[2]) if len(sys.argv) > 2 else 60
    w, h, ch, buf = read_png(path)
    print("size", w, h, "ch", ch)
    bw, bh = w // cw, max(1, (h * cw) // w // 2)
    for by in range(0, h, bh):
        row = []
        for bx in range(0, w, bw):
            n = {}
            for y in range(by, min(by + bh, h), 3):
                for x in range(bx, min(bx + bw, w), 3):
                    c = classify(*px(w, h, ch, buf, x, y))
                    n[c] = n.get(c, 0) + 1
            row.append(max(n, key=n.get))
        print("%4d %s" % (by, ''.join(row)))

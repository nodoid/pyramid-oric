#!/usr/bin/env python3
"""Extract per-chamber data from the original Spectrum screenshot map.

Source: work/original/pyramid_screens.png (120 chamber screens from
maps.speccy.cz).  For every chamber this pulls out

  * the A target (aliens to atomize), read from the scoreline,
  * the alien count, starting positions and colours,
  * the alien artwork (16x16, one colour), downsampled to the Oric's
    12x12 two-byte sprite.

and writes src/chambers.inc for the assembler.
"""
import os
import sys
from collections import deque

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
MAP = os.path.join(ROOT, 'work/original/pyramid_screens.png')

RED = (204, 0, 0)
BLACK = (0, 0, 0)
INK = {(204, 0, 204): 5, (0, 204, 204): 6, (0, 204, 0): 2,
       (204, 204, 0): 3, (255, 255, 255): 7, (204, 204, 204): 7}


def chamber_image(im, n):
    """Chamber number n (1..120): level r, position p within that level."""
    r = 1
    while n > r * (r + 1) // 2:
        r += 1
    p = n - (r - 1) * r // 2 - 1
    x = 1792 - 128 * (r - 1) + 256 * p
    y = (r - 1) * 192
    return im.crop((x, y, x + 256, y + 192)), r, p


def a_target(c):
    """Read the A number from the scoreline (bottom left)."""
    strip = c.crop((6, 183, 44, 192))
    px = strip.load()
    w, h = strip.size
    on = [any(px[x, y] not in (RED, BLACK) for y in range(h)) for x in range(w)]
    runs, s = [], None
    for x, v in enumerate(on):
        if v and s is None:
            s = x
        elif not v and s is not None:
            runs.append((s, x))
            s = None
    if s is not None:
        runs.append((s, w))
    glyphs = []
    for x0, x1 in runs[1:]:                     # skip the 'A' label
        rows = []
        for y in range(h):
            rows.append(''.join('#' if px[x, y] not in (RED, BLACK) else '.'
                                for x in range(x0, x1)))
        glyphs.append(tuple(rows))
    return ''.join(DIGITS.get(g, '?') for g in glyphs)


# 5x6 scoreline font, learned from the map (see README)
DIGITS = {}


def learn_digits(im):
    shapes = {}
    for n in range(1, 121):
        c, _, _ = chamber_image(im, n)
        strip = c.crop((6, 183, 44, 192))
        px = strip.load()
        w, h = strip.size
        on = [any(px[x, y] not in (RED, BLACK) for y in range(h))
              for x in range(w)]
        runs, s = [], None
        for x, v in enumerate(on):
            if v and s is None:
                s = x
            elif not v and s is not None:
                runs.append((s, x))
                s = None
        if s is not None:
            runs.append((s, w))
        for x0, x1 in runs[1:]:
            rows = tuple(''.join('#' if px[x, y] not in (RED, BLACK) else '.'
                                 for x in range(x0, x1)) for y in range(h))
            shapes[rows] = shapes.get(rows, 0) + 1
    order = sorted(shapes, key=lambda p: -shapes[p])
    # most common first: 2, 1, 0, 6, 4, 8, 3, 5
    for pat, ch in zip(order, '21064835'):
        DIGITS[pat] = ch


def components(c):
    """Connected blobs of one ink colour inside the playfield."""
    px = c.load()
    seen, out = set(), []
    for y in range(8, 174):
        for x in range(2, 254):
            v = px[x, y]
            if (x, y) in seen or v not in INK:
                continue
            q, pix = deque([(x, y)]), []
            seen.add((x, y))
            while q:
                cx, cy = q.popleft()
                pix.append((cx, cy))
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + dx, cy + dy
                    if (2 <= nx < 254 and 8 <= ny < 174
                            and (nx, ny) not in seen and px[nx, ny] == v):
                        seen.add((nx, ny))
                        q.append((nx, ny))
            xs = [a for a, _ in pix]
            ys = [b for _, b in pix]
            out.append(dict(color=INK[v], x0=min(xs), y0=min(ys),
                            x1=max(xs), y1=max(ys), n=len(pix)))
    return out


def group(comps):
    """Merge blobs that belong to one alien (body + antennae, say)."""
    groups = []
    for c in sorted(comps, key=lambda c: -c['n']):
        for g in groups:
            if (g['color'] == c['color']
                    and c['x0'] <= g['x1'] + 4 and c['x1'] >= g['x0'] - 4
                    and c['y0'] <= g['y1'] + 4 and c['y1'] >= g['y0'] - 4):
                g['x0'] = min(g['x0'], c['x0'])
                g['y0'] = min(g['y0'], c['y0'])
                g['x1'] = max(g['x1'], c['x1'])
                g['y1'] = max(g['y1'], c['y1'])
                g['n'] += c['n']
                break
        else:
            groups.append(dict(c))
    return [g for g in groups if g['n'] >= 20 and g['x1'] - g['x0'] >= 6]


def sprite(c, g):
    """16x16 box around an alien, white-on-black, then 12x12 for the Oric."""
    w = g['x1'] - g['x0'] + 1
    h = g['y1'] - g['y0'] + 1
    ox = g['x0'] - max(0, (16 - w) // 2)
    oy = g['y0'] - max(0, (16 - h) // 2)
    px = c.load()
    big = []
    for y in range(16):
        row = []
        for x in range(12):
            sx = ox + x * 16 // 12
            sy = oy + y * 16 // 12
            row.append(1 if 0 <= sx < 256 and 0 <= sy < 192
                       and px[sx, sy] in INK else 0)
        big.append(row)
    return tuple(tuple(r) for r in big)


def oric_bytes(art):
    """12x12 bitmap -> 12 rows of (byte0, byte1); bit 5 is the left pixel."""
    rows = []
    for row in art:
        b0 = b1 = 0
        for i, p in enumerate(row):
            if p:
                if i < 6:
                    b0 |= 1 << (5 - i)
                else:
                    b1 |= 1 << (11 - i)
        # bit 6 marks a pattern byte (an attribute byte has bit 6 clear)
        rows.append((b0 | 0x40, b1 | 0x40))
    return rows


def main():
    im = Image.open(MAP).convert('RGB')
    learn_digits(im)
    ch_a, ch_n = [], []
    ch_x, ch_y, ch_c, ch_s = [], [], [], []
    designs = {}
    used = 0
    for n in range(1, 121):
        c, r, p = chamber_image(im, n)
        a = a_target(c)
        aliens = group(components(c))
        # chamber 1 has the START caption and Ziggy drawn in the middle
        if n == 1:
            aliens = [g for g in aliens
                      if not (90 <= g['x0'] <= 170 and 55 <= g['y0'] <= 115)]
        aliens.sort(key=lambda g: (g['y0'] // 8, g['x0']))
        aliens = aliens[:8]
        ch_a.append(int(a) if a.isdigit() else 12)
        ch_n.append(len(aliens))
        for i in range(8):
            if i < len(aliens):
                g = aliens[i]
                # 256x192 screen -> 26 byte columns (168 px) x 133 rows
                ch_x.append(max(0, min(25, (g['x0'] + g['x1']) * 26 // 512)))
                ch_y.append(max(0, min(132, (g['y0'] + g['y1']) * 133 // 384)))
                ch_c.append(g['color'])
                art = sprite(c, g)
                if art not in designs:
                    designs[art] = len(designs)
                ch_s.append(designs[art])
                used += 1
            else:
                ch_x.append(0)
                ch_y.append(0)
                ch_c.append(7)
                ch_s.append(0)

    out = ['; generated by tools/genchambers.py from the original chamber screens',
           '; x: play column 0..25, y: play row 0..132, colour: Oric ink']
    out.append('ch_a:')
    for i in range(0, 120, 20):
        out.append('        .byte ' + ', '.join('%d' % v for v in ch_a[i:i + 20]))
    out.append('ch_n:')
    for i in range(0, 120, 20):
        out.append('        .byte ' + ', '.join('%d' % v for v in ch_n[i:i + 20]))
    for name, tab in (('ch_x', ch_x), ('ch_y', ch_y), ('ch_c', ch_c),
                      ('ch_s', ch_s)):
        out.append(name + ':')
        for i in range(0, 120, 10):
            out.append('        .byte ' + ', '.join('%d' % v for v in tab[8 * i:8 * i + 80]))
    out.append('alien_lo:')
    out.append('        .byte ' + ', '.join('<alien%d' % i for i in range(len(designs))))
    out.append('alien_hi:')
    out.append('        .byte ' + ', '.join('>alien%d' % i for i in range(len(designs))))
    for art, idx in sorted(designs.items(), key=lambda kv: kv[1]):
        out.append('alien%d:' % idx)
        for b0, b1 in oric_bytes(art):
            out.append('        .byte $%02X, $%02X' % (b0, b1))
    open(os.path.join(ROOT, 'src/chambers.inc'), 'w').write('\n'.join(out) + '\n')
    print('chambers 1..120, %d alien slots, %d unique designs' % (used, len(designs)))
    print('A values:', ' '.join(str(v) for v in ch_a))
    print('counts :', ' '.join(str(v) for v in ch_n))


if __name__ == '__main__':
    main()

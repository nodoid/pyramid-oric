#!/usr/bin/env python3
"""Side-by-side comparison: original ZX Spectrum chamber vs the Oric port.

The Spectrum side is cut out of the 120-chamber screenshot map
(work/original/pyramid_screens.png, from maps.speccy.cz).  The Oric side is
rendered by the harness from the real build, with chamber_init jumped into for
the requested level/position.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from PIL import Image, ImageDraw                      # noqa: E402
import autoplay as A                                  # noqa: E402
import simrender as S                                 # noqa: E402

ROOT = A.ROOT
SHOTS = os.path.join(ROOT, 'work/original/pyramid_screens.png')


def spectrum(r, p):
    """Chamber (level r 1..15, position p 0..r-1) from the screenshot map."""
    im = Image.open(SHOTS).convert('RGB')
    x = 1792 - 128 * (r - 1) + 256 * p
    y = (r - 1) * 192
    return im.crop((x, y, x + 256, y + 192))


def oric(r, p):
    """Same chamber as the port builds it, rendered by the harness."""
    g = A.Game()
    g.to_frame()                      # let start: build the screen tables
    g.mem[A.clev] = r
    g.mem[A.cpos] = p
    g.cpu.pc = g.lab['chamber_init']
    g.to_frame()
    for _ in range(3):
        g.frame(0)
    tmp = os.path.join(ROOT, 'build/cmp_%d_%d.png' % (r, p))
    S.render(g.mem, tmp)
    return Image.open(tmp).convert('RGB')


def main():
    picks = [(1, 0), (2, 0), (10, 0), (15, 0)]
    scale = 2
    pad, label_h = 8, 18
    cell_w = 256 * scale
    cell_h = 192 * scale
    W = pad + cell_w * 2 + pad
    H = label_h + len(picks) * (cell_h + label_h + pad) + pad
    out = Image.new('RGB', (W, H), (24, 24, 24))
    d = ImageDraw.Draw(out)
    d.text((pad, 2), 'ZX SPECTRUM (original)', fill=(255, 255, 255))
    d.text((pad + cell_w + pad, 2), 'ORIC-1 (port)', fill=(255, 255, 255))
    y = label_h
    for (r, p), ch in zip(picks, (1, 2, 55, 106)):
        d.text((pad, y), 'chamber %d  (level %d, position %d)' % (ch, r, p + 1),
               fill=(200, 200, 200))
        y += label_h
        a = spectrum(r, p).resize((cell_w, cell_h), Image.NEAREST)
        b = oric(r, p).resize((cell_w, cell_h), Image.NEAREST)
        if b.size[1] < cell_h:
            bb = Image.new('RGB', (cell_w, cell_h), (0, 0, 0))
            bb.paste(b, (0, 0))
            b = bb
        out.paste(a, (pad, y))
        out.paste(b, (pad + cell_w + pad, y))
        y += cell_h + pad
    out.save(os.path.join(ROOT, 'docs/comparison.png'))
    print('wrote docs/comparison.png', out.size)


if __name__ == '__main__':
    main()

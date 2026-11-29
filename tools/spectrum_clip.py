#!/usr/bin/env python3
"""Replay the original's RZX recording and save a clip of the Spectrum game.

The RZX playthrough in work/original is replayed with SkoolKit's Z80 simulator;
frames between START and END are written as an animated GIF (and a contact
sheet), so the port can be shown beside the real ZX Spectrum version.

    python3 tools/spectrum_clip.py               # defaults: 3120..3320
    python3 tools/spectrum_clip.py 3600 3800 2   # another window, every 2nd frame
"""
import os
import sys
from types import SimpleNamespace

sys.path.insert(0, '/Users/pauljohnson/Library/Python/3.9/lib/python/site-packages')

from PIL import Image, ImageDraw                        # noqa: E402
from skoolkit import rzxplay                            # noqa: E402
from skoolkit.config import get_config                  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RZX = os.path.join(ROOT, 'work/original/pyramid.rzx')

PALETTE = [
    (0, 0, 0), (0, 0, 205), (205, 0, 0), (205, 0, 205),
    (0, 205, 0), (0, 205, 205), (205, 205, 0), (205, 205, 205),
    (0, 0, 0), (0, 0, 255), (255, 0, 0), (255, 0, 255),
    (0, 255, 0), (0, 255, 255), (255, 255, 0), (255, 255, 255),
]

BORDER = 12


def border_colour(border):
    """rzxplay hands us [(ULA colour, line count), ...]; use the first run."""
    if isinstance(border, (list, tuple)) and border:
        first = border[0]
        if isinstance(first, (list, tuple)):
            return PALETTE[int(first[0]) & 0x0F]
        return PALETTE[int(first) & 0x0F]
    return PALETTE[int(border or 0) & 0x0F]


def screen_image(scr, border=7):
    """256x192 Spectrum screen from the ULA bytes, with a border frame."""
    im = Image.new('RGB', (256 + BORDER * 2, 192 + BORDER * 2), border_colour(border))
    px = im.load()
    for y in range(192):
        addr = ((y & 0xC0) << 5) | ((y & 7) << 8) | ((y & 0x38) << 2)
        attr = 0x1800 + (y // 8) * 32
        for xb in range(32):
            bits = scr[addr + xb]
            a = scr[attr + xb]
            bright = 8 if a & 0x40 else 0
            ink = (a & 7) | bright
            paper = ((a >> 3) & 7) | bright
            for b in range(8):
                c = ink if bits & (0x80 >> b) else paper
                px[xb * 8 + b + BORDER, y + BORDER] = PALETTE[c]
    return im


class Clip:
    """Saves frames in [start, end) stepped by `step`, then stops the replay."""

    def __init__(self, start, end, step):
        self.start, self.end, self.step = start, end, step
        self.frames = []

    def draw(self, scr, frame, border):
        if frame >= self.end:
            return False                    # tell rzxplay to stop
        if frame >= self.start and (frame - self.start) % self.step == 0:
            self.frames.append((frame, screen_image(bytes(scr), border)))
        return True


def main():
    start = int(sys.argv[1]) if len(sys.argv) > 1 else 3120
    end = int(sys.argv[2]) if len(sys.argv) > 2 else 3320
    step = int(sys.argv[3]) if len(sys.argv) > 3 else 2

    clip = Clip(start, end, step)
    rzxplay.get_screen = lambda *a, **k: clip
    opts = SimpleNamespace(
        infile=RZX, snapshot=None, screen=1, scale=2, fps=-1, map=None,
        trace=None, stop=None, quiet=True, force=True, flags='0', cmio=False,
        python=True, dump=None,
    )
    rzxplay.run(opts.infile, opts, get_config('rzxplay'))

    if not clip.frames:
        print('no frames captured')
        return 1

    docs = os.path.join(ROOT, 'docs')
    gif = os.path.join(docs, 'spectrum.gif')
    imgs = [im for _, im in clip.frames]
    # the Spectrum runs at 50 Hz, so every `step` frames is step/50 seconds;
    # this PIL build writes GIF delays at four times the ms value it is given
    delay = max(2, int(round(1000 * step / 50 / 4)))
    imgs[0].save(gif, save_all=True, append_images=imgs[1:],
                 duration=delay, loop=0, optimize=True)
    print('wrote', gif, len(imgs), 'frames',
          '(%d..%d)' % (clip.frames[0][0], clip.frames[-1][0]))

    # contact sheet: six evenly spaced frames, labelled with their frame numbers
    picks = [clip.frames[i] for i in range(0, len(clip.frames),
                                            max(1, len(clip.frames) // 6))][:6]
    w, h = picks[0][1].size
    sheet = Image.new('RGB', (w * 3 + 8 * 4, (h + 16) * 2 + 8 * 3), (24, 24, 24))
    d = ImageDraw.Draw(sheet)
    for i, (frame, im) in enumerate(picks):
        x = 8 + (i % 3) * (w + 8)
        y = 8 + (i // 3) * (h + 16 + 8)
        sheet.paste(im, (x, y))
        d.text((x, y + h + 2), 'frame %d' % frame, fill=(200, 200, 200))
    out = os.path.join(docs, 'spectrum_frames.png')
    sheet.save(out)
    print('wrote', out)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())

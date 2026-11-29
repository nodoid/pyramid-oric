#!/usr/bin/env python3
"""Headless autoplay for THE PYRAMID.

Runs the real .tap under py65 and steers the capsule one frame at a time by
reading the game's zero page.  The frame delay is patched out so a chamber
can be played in seconds; game logic is untouched.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, '/Users/pauljohnson/Library/Python/3.9/lib/python/site-packages')
sys.path.insert(0, HERE)

from py65.devices.mpu6502 import MPU            # noqa: E402
from py65.memory import ObservableMemory       # noqa: E402
import simrender as S                          # noqa: E402

ROOT = os.path.dirname(HERE)

# zero page addresses (keep in sync with src/pyramid.s)
pcol, prow, power, kills, carry = 0x10, 0x11, 0x12, 0x13, 0x14
lives, chlo, fldL, fldR = 0x16, 0x18, 0x1F, 0x20
cact, cst, ctime, ccol, crow = 0x22, 0x23, 0x26, 0x24, 0x25
sact, lvl, lay, clev, cpos = 0x78, 0x38, 0x7B, 0x7C, 0x7D
sx, sdir, pfacing = 0x74, 0x79, 0xA9
score_lo, score_hi, atgt = 0x2C, 0x2D, 0x7F

AX, AY, AAL = 0x40, 0x48, 0x60
MAX_PCOL, MAX_PROW = 26, 134

LEFT, RIGHT, UP, DOWN, FIRE = (S.KEY['LEFT'], S.KEY['RIGHT'],
                               S.KEY['UP'], S.KEY['DOWN'], S.KEY['FIRE'])


def labels(build='pyramid'):
    out = {}
    path = os.path.join(ROOT, 'build', build + '.lbl')
    for line in open(path):
        parts = line.split()
        if len(parts) >= 3 and parts[0] == 'al':
            out[parts[2].lstrip('.')] = int(parts[1], 16)
    return out


class Game:
    def __init__(self, tap='build/PYRAMID_DEMO.TAP', lbl='pyramid_demo', fast=True):
        tap = os.path.join(ROOT, tap)
        self.start, data = S.load_tap(tap)
        self.mem = ObservableMemory(subject=bytearray(0x10000))
        for i, b in enumerate(data):
            self.mem[self.start + i] = b
        self.mem[0xF561:0xF561 + len(S.STUB)] = S.STUB
        self.mem[0xF590:0xF590 + len(S.STUB_AY)] = S.STUB_AY
        self.mem[0x02FF] = 0
        self.lab = labels(lbl)
        if fast:
            # replace the busy-wait frame delay with RTS (timing only)
            self.mem[self.lab['wait_frame']] = 0x60
            self.mem[self.lab['delay']] = 0x60
        self.cpu = MPU(memory=self.mem)
        self.cpu.pc = self.start
        self.cpu.sp = 0xFF
        self.frames = 0
        self.steps = 0
        self.frame_pc = self.lab['frame_loop']

    # ---- execution -------------------------------------------------------
    def to_frame(self, limit=20_000_000):
        """Run until the main loop is entered."""
        while self.steps < limit:
            self.cpu.step()
            self.steps += 1
            if self.cpu.pc == self.frame_pc:
                self.mem[0xA7] = 1      # map screen: don't wait for P
                return True
        return False

    def frame(self, key=0, limit=2_000_000):
        """Run one whole game frame with `key` held."""
        self.mem[0x02FF] = key
        if self.cpu.pc != self.frame_pc:
            self.to_frame(limit)
        n = 0
        while n < limit:
            self.cpu.step()
            self.steps += 1
            n += 1
            if self.cpu.pc == self.frame_pc:
                self.frames += 1
                return True
        return False

    def keys(self, key, frames):
        for _ in range(frames):
            self.frame(key)

    # ---- state -----------------------------------------------------------
    def state(self):
        m = self.mem
        return dict(pcol=m[pcol], prow=m[prow], power=m[power], kills=m[kills],
                    carry=m[carry], lives=m[lives], chamber=m[chlo],
                    fldL=m[fldL], fldR=m[fldR], cact=m[cact], cst=m[cst],
                    ccol=m[ccol], crow=m[crow], lvl=m[lvl], lay=m[lay],
                    clev=m[clev], cpos=m[cpos], atgt=m[atgt],
                    score=m[score_hi] * 256 + m[score_lo],
                    aliens=[(m[AX + i], m[AY + i]) for i in range(8)
                            if m[AAL + i]])

    def shot(self, path):
        S.render(self.mem, os.path.join(ROOT, path))

    def in_loop(self):
        return self.cpu.pc == self.frame_pc


# ---- controller ----------------------------------------------------------
def toward(pcol_v, prow_v, tx, ty_r, ty_d):
    """Move toward a target, vertical first (dx/dy are the hit windows)."""
    if ty_r - ty_d > prow_v:
        return DOWN
    if ty_r + ty_d < prow_v:
        return UP
    if tx > pcol_v + 1:
        return RIGHT
    if tx < pcol_v - 1:
        return LEFT
    return 0


def goto_gate(m):
    """Stand in an open doorway, else weaken the weaker field."""
    if m[fldL] == 0xFF:
        gx = 5
    elif m[fldR] == 0xFF:
        gx = 23
    else:
        gx = 5 if m[fldL] <= m[fldR] else 23
    if m[prow] < 128:
        return DOWN
    if m[prow] > MAX_PROW:
        return UP
    if m[pcol] < gx:
        return RIGHT
    if m[pcol] > gx + 2:
        return LEFT
    return 0


def choose(m, last=None):
    if m[chlo] == 0:
        return 0
    if m[carry] or m[fldL] == 0xFF or m[fldR] == 0xFF:
        return goto_gate(m)

    # keep clear of a crystal that cannot be picked up yet
    if m[cact] and m[cst] != 2:
        if abs(m[pcol] - m[ccol]) < 3 and abs(m[prow] - m[crow]) < 9:
            return UP if m[crow] > m[prow] else DOWN

    if m[cact]:
        # cyan crystal: fly into it
        if abs(m[pcol] - m[ccol]) < 2 and abs(m[prow] - m[crow]) < 7:
            return 0
        return toward(m[pcol], m[prow], m[ccol], m[crow], 4)

    alive = [(i, m[AX + i], m[AY + i]) for i in range(8) if m[AAL + i]]
    if not alive:
        # nothing to shoot: wait for the crystal in the middle, out of the way
        # of aliens respawning through the top of the chamber
        if m[prow] < 66:
            return DOWN
        if m[prow] > 74:
            return UP
        return 0
    # nearest alien to the shot line (prow + 4)
    i, tx, ty = min(alive, key=lambda a: (abs(a[2] - m[prow] - 4),
                                          abs(a[1] - m[pcol])))
    dx = tx - m[pcol]
    dy = ty - (m[prow] + 4)
    if abs(dx) < 3:                     # never let one get close enough to touch
        return LEFT if dx >= 0 else RIGHT
    if dy > 5:
        return DOWN
    if dy < -5:
        return UP
    # the shot leaves the side the capsule faces, so turn before firing
    want = 0 if dx > 0 else 1
    if 2 <= abs(dx) <= 14:
        if m[pfacing] != want:
            return RIGHT if want == 0 else LEFT
        return FIRE
    return RIGHT if dx > 0 else LEFT


def play(game, frames=4000, verbose=True, shots=None, stop_level=99):
    """Play until the chamber changes `stop_level` times or frames run out."""
    start_ch, start_lvl = game.mem[chlo], game.mem[clev]
    events = []
    stuck = 0
    last_pos = None
    for _ in range(frames):
        m = game.mem
        key = choose(m)
        pos = (m[pcol], m[prow])
        if key and pos == last_pos:
            stuck += 1
            if stuck > 6:
                key = RIGHT if key in (UP, DOWN) else DOWN
                if stuck > 14:
                    stuck = 0
        else:
            stuck = 0
        last_pos = pos
        if not game.frame(key):
            events.append(('halt', game.frames))
            break
        if shots and game.frames in shots:
            game.shot(shots[game.frames])
        st = game.state()
        if st['chamber'] != start_ch:
            start_ch = st['chamber']
            events.append(('chamber', game.frames, st['chamber'], st['lvl'],
                           st['score'], st['lives']))
            if verbose:
                print('  chamber %3d  level %2d  score %6d  lives %d  (frame %d)'
                      % (st['chamber'], st['lvl'], st['score'], st['lives'],
                         game.frames))
            if st['lvl'] > stop_level or st['lvl'] >= 16:
                break
        if st['lives'] != 3:
            events.append(('life', game.frames, st['lives']))
    return events


if __name__ == '__main__':
    g = Game()
    ok = g.to_frame()
    print('reached frame loop:', ok, 'frames', g.frames,
          'state', g.state())
    play(g, frames=int(sys.argv[1]) if len(sys.argv) > 1 else 600)
    g.shot('build/t_auto.png')
    print('final', g.state())

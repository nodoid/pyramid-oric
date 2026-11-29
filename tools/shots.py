#!/usr/bin/env python3
"""Regenerate the simulator screenshots in docs/."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import autoplay as A                                   # noqa: E402
import simrender as S                                  # noqa: E402


def title():
    mem, cpu, n = S.run(os.path.join(A.ROOT, 'build/PYRAMID.TAP'), 320000)
    S.render(mem, os.path.join(A.ROOT, 'docs/title_sim.png'))


def chamber(n, frames, name):
    g = A.Game()
    g.to_frame()
    for _ in range(n - 1):
        g.mem[A.fldL] = 0xFF
        g.mem[0x10], g.mem[0x11] = 5, 130
        g.frame(0)
    g.keys(0, frames)
    g.shot('docs/' + name)


def play_until(cond, name, frames=6000):
    """Autoplay until cond(state) is true, then screenshot."""
    g = A.Game()
    g.to_frame()
    for _ in range(frames):
        if cond(g.state()):
            g.shot('docs/' + name)
            return True
        g.frame(A.choose(g.mem))
    print('  (never reached', name, ')')
    return False


def escaped():
    g = A.Game()
    g.to_frame()
    for _ in range(16):
        g.mem[A.fldL] = 0xFF
        g.mem[0x10], g.mem[0x11] = 5, 130
        if not g.frame(0, limit=200000):
            break
    g.shot('docs/escaped_sim.png')


if __name__ == '__main__':
    title()
    chamber(1, 90, 'chamber_sim.png')
    chamber(2, 140, 'chamber2_sim.png')
    escaped()
    play_until(lambda s: s['carry'] == 1, 'carry_sim.png')
    play_until(lambda s: s['fldL'] == 0xFF, 'gate_open_sim.png')

#!/usr/bin/env python3
"""Deterministic checks for the chamber loop.

Each check forces one situation by writing the game's variables (the same
values play would produce) and then runs real frames, so the code paths
being exercised are the game's own.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import autoplay as A                                   # noqa: E402

fails = []


def check(name, cond, detail=''):
    print(('  ok   ' if cond else '  FAIL ') + name + ('  ' + detail if detail else ''))
    if not cond:
        fails.append(name)


def fresh():
    g = A.Game()
    assert g.to_frame(), 'never reached the frame loop'
    return g


def chamber_table(name):
    """One of the generated per-chamber tables in src/chambers.inc."""
    text = open(os.path.join(A.ROOT, 'src/chambers.inc')).read()
    body = text.split(name + ':', 1)[1].splitlines()[1:]
    vals = []
    for line in body:
        line = line.strip()
        if not line.startswith('.byte'):
            break
        vals += [int(v, 0) for v in line[5:].split(',')]
    return vals


CH_A = chamber_table('ch_a')
CH_N = chamber_table('ch_n')


def poke(g, **kw):
    m = g.mem
    for k, v in kw.items():
        adr = getattr(A, k)
        m[adr] = v & 0xFF


def crystal(g, state):
    """Place a crystal where the capsule is, with the right timer phase."""
    ctime = {0: 0, 1: 80, 2: 130}[state]
    poke(g, cact=1, cst=state, ctime=ctime, ccol=g.mem[A.pcol], crow=g.mem[A.prow])


def main():
    print('chamber boot')
    g = fresh()
    s = g.state()
    check('chamber 1 on level 1', (s['chamber'], s['lvl'], s['clev']) == (1, 1, 1), str(s['chamber']))
    check('aliens match the original chamber', len(s['aliens']) == CH_N[0],
          '%d (original %d)' % (len(s['aliens']), CH_N[0]))
    check('alien counter armed', s['kills'] == s['atgt'] == CH_A[0], str(s['kills']))
    check('shield full', s['power'] == 100, str(s['power']))
    check('chamber 1 fields are magenta (one crystal each)', (s['fldL'], s['fldR']) == (0, 0),
          'fldL=%d fldR=%d' % (s['fldL'], s['fldR']))

    print('crystal states')
    poke(g, pcol=2, prow=20)
    # white crystal atomizes an alien on contact
    a0x, a0y = g.mem[A.AX], g.mem[A.AY]
    poke(g, cact=1, cst=0, ctime=0, ccol=a0x, crow=a0y)
    g.frame(0)
    check('white crystal destroys alien', g.mem[A.AAL] == 0 and g.mem[A.cact] == 1)

    g = fresh()
    poke(g, pcol=2, prow=20)
    a1x, a1y = g.mem[A.AX + 1], g.mem[A.AY + 1]
    poke(g, cact=1, cst=1, ctime=80, ccol=a1x, crow=a1y)
    g.frame(0)
    check('yellow crystal destroyed by alien',
          g.mem[A.cact] == 0 and g.mem[A.AAL + 1] == 1)

    g = fresh()
    crystal(g, 0)
    g.frame(0)
    check('white crystal cannot be picked up', g.mem[A.carry] == 0 and g.mem[A.cact] == 1)
    check('white contact drains shield', g.mem[A.power] < 100, str(g.mem[A.power]))
    crystal(g, 1)
    g.frame(0)
    check('yellow crystal cannot be picked up', g.mem[A.carry] == 0)
    crystal(g, 2)
    g.frame(0)
    check('cyan crystal is picked up', g.mem[A.carry] == 1 and g.mem[A.cact] == 0)

    print('firing direction')
    fg = fresh()
    p0 = fg.mem[A.pcol]
    check('capsule starts facing left', fg.mem[A.pfacing] == 1, str(fg.mem[A.pfacing]))
    fg.frame(A.FIRE)
    check('shot leaves to the left', fg.mem[A.sdir] == 1 and fg.mem[A.sx] < p0,
          'sdir=%d sx=%d pcol=%d' % (fg.mem[A.sdir], fg.mem[A.sx], p0))
    fg = fresh()
    fg.frame(A.RIGHT)
    p1 = fg.mem[A.pcol]
    check('moving right turns the capsule', fg.mem[A.pfacing] == 0 and p1 == p0 + 1,
          'pfacing=%d pcol=%d' % (fg.mem[A.pfacing], p1))
    fg.frame(A.FIRE)
    check('shot leaves to the right', fg.mem[A.sdir] == 0 and fg.mem[A.sx] > p1,
          'sdir=%d sx=%d pcol=%d' % (fg.mem[A.sdir], fg.mem[A.sx], p1))

    print('map screen')
    mg = fresh()
    poke(mg, fldL=0xFF, pcol=5, prow=130)
    mg.frame(0)                     # walk out of chamber 1
    check('map records the route', mg.mem[0x90] == 0x03, '%02X' % mg.mem[0x90])
    mg.mem[0xA7] = 0                # this time hold the map for P
    mg.cpu.pc = mg.lab['chamber_init']
    wait = mg.lab['mw_wait']
    for _ in range(300000):
        mg.cpu.step()
        if mg.cpu.pc == wait:
            break
    check('map waits for P', mg.cpu.pc == wait, '%04X' % mg.cpu.pc)
    mg.mem[0x02FF] = 0xF7           # the harness's P
    for _ in range(4000):
        mg.cpu.step()
    mg.mem[0x02FF] = 0
    check('P starts the chamber', mg.cpu.pc != wait, '%04X' % mg.cpu.pc)

    print('sound')
    sg = fresh()
    ayw = []
    armed = [True]

    def on_ay(addr, value):
        # the AY is written through VIA port A: register number, then data
        if not armed[0]:
            return
        if ayw and ayw[-1][1] is None:
            ayw[-1][1] = value
        else:
            ayw.append([value, None])

    sg.mem.subscribe_to_write([0x30F], on_ay)
    sg.frame(A.FIRE)
    armed[0] = False
    check('firing plays an AY note', [8, 12] in ayw, str(ayw))

    print('force fields and exits')
    poke(g, fldL=3)                 # drop mechanics use a yellow field
    poke(g, pcol=5, prow=130)
    g.frame(0)
    check('drop weakens the left field', g.mem[A.fldL] == 2 and g.mem[A.carry] == 0,
          'fldL=%d' % g.mem[A.fldL])
    for want in (1, 0, 0xFF):
        crystal(g, 2)
        poke(g, pcol=5, prow=130)
        g.frame(0)                  # collect the crystal this frame
        g.frame(0)                  # the next frame drops it on the field
        check('field state -> %02X' % want, g.mem[A.fldL] == want,
              'fldL=%02X' % g.mem[A.fldL])
    check('field became neutralized', g.mem[A.fldL] == 0xFF)

    before = g.state()
    g.frame(0)                      # standing in the open exit
    s = g.state()
    check('exit advances the chamber', s['chamber'] == 2 and s['clev'] == 2,
          'chamber=%d level=%d' % (s['chamber'], s['clev']))
    check('score banked', s['score'] > before['score'], '%d -> %d' % (before['score'], s['score']))
    check('new chamber resets', s['power'] == 100 and s['kills'] == s['atgt'] == CH_A[1],
          'power=%d kills=%d' % (s['power'], s['kills']))
    check('chamber 2 fields are green (two crystals each)',
          (s['fldL'], s['fldR']) == (1, 1),
          'fldL=%d fldR=%d' % (s['fldL'], s['fldR']))
    check('chambers are open, as in the original', s['lay'] == 0, 'lay=%d' % s['lay'])

    print('right exit route')
    g = fresh()
    poke(g, fldL=0xFF, pcol=5, prow=130)
    g.frame(0)                      # level 2, position 0
    poke(g, fldR=0xFF, pcol=23, prow=130)
    g.frame(0)                      # right exit: one chamber further right
    s = g.state()
    check('right exit shifts position', s['clev'] == 3 and s['cpos'] == 1,
          'clev=%d cpos=%d chamber=%d' % (s['clev'], s['cpos'], s['chamber']))

    # The level below always has one more chamber, so the rightmost chamber of
    # a level can still use its right exit: chamber 3 (level 2, last) -> 6.
    g = fresh()
    poke(g, fldR=0xFF, pcol=23, prow=130)
    g.frame(0)                      # chamber 1 right exit -> chamber 3
    s = g.state()
    check('right exit from the top chamber',
          (s['chamber'], s['clev'], s['cpos']) == (3, 2, 1),
          'chamber=%d clev=%d cpos=%d' % (s['chamber'], s['clev'], s['cpos']))
    poke(g, fldR=0xFF, pcol=23, prow=130)
    g.frame(0)                      # chamber 3 (last on level 2) right -> 6
    s = g.state()
    check('right exit works from a level\'s last chamber',
          (s['chamber'], s['clev'], s['cpos']) == (6, 3, 2),
          'chamber=%d clev=%d cpos=%d' % (s['chamber'], s['clev'], s['cpos']))

    print('lives and game over')
    g = fresh()
    poke(g, power=0)
    ax, ay = g.mem[A.AX], g.mem[A.AY]
    poke(g, pcol=ax, prow=ay)
    g.frame(0)
    check('shield empty costs a life', g.mem[A.lives] == 2 and g.mem[A.chlo] == 1)
    poke(g, lives=1, power=0)
    ax, ay = g.mem[A.AX], g.mem[A.AY]
    poke(g, pcol=ax, prow=ay)
    ok = g.frame(0)
    check('last life ends the game', g.mem[A.lives] == 0 and not ok)

    print('pyramid descent')
    g = fresh()
    seen, counts = [], []
    for _ in range(16):
        s = g.state()
        if s['chamber']:
            seen.append(s['chamber'])
            counts.append(len(s['aliens']))
        poke(g, fldL=0xFF, pcol=5, prow=130)
        if not g.frame(0, limit=200000):
            break
    s = g.state()
    check('all 15 levels reached', len(seen) == 15, str(seen))
    check('escaped the pyramid', not g.in_loop(), 'chamber %d' % s['chamber'])
    check('every chamber has the original\'s alien count',
          counts == [CH_N[c - 1] for c in seen], str(counts))
    g.shot('build/t_escaped.png')

    print()
    print('%d checks failed' % len(fails))
    return 1 if fails else 0


if __name__ == '__main__':
    sys.exit(main())

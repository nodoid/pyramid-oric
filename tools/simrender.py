#!/usr/bin/env python3
"""Run the Oric binary under py65, with optional scripted key presses,
and render its HIRES screen to a PNG."""
import sys, zlib, struct, os
sys.path.insert(0, '/Users/pauljohnson/Library/Python/3.9/lib/python/site-packages')
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

SCREEN = 0xA000
PAL = [(0, 0, 0), (255, 0, 0), (0, 255, 0), (255, 255, 0),
       (0, 0, 255), (255, 0, 255), (0, 255, 255), (255, 255, 255)]

# keyboard stub: A = $84 when X == *$02FF else A = 0, then RTS
STUB = bytes([0x8A,              # TXA
              0xCD, 0xFF, 0x02,  # CMP $02FF
              0xD0, 0x04,        # BNE +4
              0xA9, 0x84,        # LDA #$84
              0x60,              # RTS
              0xEA,              # NOP
              0xA9, 0x00,        # LDA #$00
              0x60])             # RTS

# AY write stub: A = register, X = value -> a register/value pair on $030F,
# which is what the real VIA/AY handshake looks like from the harness
STUB_AY = bytes([0x8D, 0x0F, 0x03,   # STA $030F (register)
                 0x8E, 0x0F, 0x03,   # STX $030F (value)
                 0x60])              # RTS

KEY = dict(LEFT=0xDF, RIGHT=0x7F, UP=0xF7, DOWN=0xBF, FIRE=0xFE)


def load_tap(path):
    tap = open(path, 'rb').read()
    assert tap[:4] == b'\x16\x16\x16\x24', "not an Oric tap"
    start = (tap[10] << 8) | tap[11]
    pos = 4 + 9
    while tap[pos] != 0:
        pos += 1
    return start, tap[pos + 1:]


def run(path, steps=6000000, windows=(), trace=False):
    start, data = load_tap(path)
    mem = ObservableMemory(subject=bytearray(0x10000))
    for i, b in enumerate(data):
        mem[start + i] = b
    mem[0xF561:0xF561 + len(STUB)] = STUB
    mem[0xF590:0xF590 + len(STUB_AY)] = STUB_AY
    mem[0x02FF] = 0
    cpu = MPU(memory=mem)
    cpu.pc = start
    cpu.sp = 0xFF
    pcs = []
    n = 0
    cur = -1
    try:
        while n < steps:
            if trace:
                pcs.append(cpu.pc)
                if len(pcs) > 30:
                    pcs.pop(0)
            key = 0
            for a, b, m in windows:
                if a <= n < b:
                    key = m
                    break
            if key != cur:
                mem[0x02FF] = key
                cur = key
            cpu.step()
            n += 1
            if cpu.pc < start:
                print("crash: pc $%04X step %d" % (cpu.pc, n))
                if trace:
                    print("trace:", " ".join("%04X" % a for a in pcs))
                break
    except Exception as e:
        print("exception at $%04X: %s" % (cpu.pc, e))
    return mem, cpu, n


def render(mem, out, scale=3):
    w, h = 240, 200
    img = [[(0, 0, 0)] * w for _ in range(h)]
    for y in range(h):
        base = SCREEN + y * 40
        fg, bg = 7, 0
        x = 0
        for b in range(40):
            v = mem[base + b]
            if (v & 0x60) == 0:
                # attribute byte: 6 pixels of paper, then it takes effect
                kind = v & 0x18
                if kind == 0x00:
                    fg = v & 7
                elif kind == 0x10:
                    bg = v & 7
                for i in range(6):
                    if x + i < w:
                        img[y][x + i] = PAL[bg]
                x += 6
                continue
            for i in range(6):
                if x + i < w:
                    on = v & (1 << (5 - i))
                    img[y][x + i] = PAL[fg if on else bg]
            x += 6
    rows = []
    for y in range(h * scale):
        row = bytearray([0])
        sy = y // scale
        for x in range(w * scale):
            row += bytes(img[sy][x // scale])
        rows.append(bytes(row))
    raw = b''.join(rows)

    def chunk(t, d):
        c = struct.pack('>I', len(d)) + t + d
        return c + struct.pack('>I', zlib.crc32(t + d) & 0xFFFFFFFF)

    png = b'\x89PNG\r\n\x1a\n'
    png += chunk(b'IHDR', struct.pack('>IIBBBBB', w * scale, h * scale, 8, 2, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(raw, 9))
    png += chunk(b'IEND', b'')
    open(out, 'wb').write(png)
    print("wrote", out)


if __name__ == '__main__':
    tap = sys.argv[1] if len(sys.argv) > 1 else 'build/PYRAMID.TAP'
    out = sys.argv[2] if len(sys.argv) > 2 else 'build/screen.png'
    steps = int(sys.argv[3]) if len(sys.argv) > 3 else 3000000
    mem, cpu, n = run(tap, steps)
    print("steps", n, "PC=%04X" % cpu.pc)
    render(mem, out)

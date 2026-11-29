#!/usr/bin/env python3
"""Run build/PYRAMID.BIN under py65, trace crashes, and render the HIRES screen."""
import sys
sys.path.insert(0, '/Users/pauljohnson/Library/Python/3.9/lib/python/site-packages')
from py65.devices.mpu6502 import MPU
from py65.memory import ObservableMemory

SCREEN = 0xA000

tap = open('build/PYRAMID.TAP', 'rb').read()
assert tap[:4] == b'\x16\x16\x16\x24'
START = (tap[10] << 8) | tap[11]          # header[6..7] = start address (big endian)
pos = 4 + 9
while tap[pos] != 0:
    pos += 1
pos += 1
data = tap[pos:]

mem = ObservableMemory(subject=bytearray(0x10000))
for i, b in enumerate(data):
    mem[START + i] = b
mem[0xF561] = 0x60          # ROM keyboard scanner stub: no key pressed

cpu = MPU(memory=mem)
cpu.pc = START
cpu.sp = 0xFF

history = []
n = 0
stop_reason = "cycle budget"
try:
    while n < 6000000:
        pc = cpu.pc
        history.append(pc)
        if len(history) > 48:
            history.pop(0)
        cpu.step()
        n += 1
        if cpu.pc < START:
            stop_reason = "left program at step %d" % n
            break
except Exception as e:
    stop_reason = "exception at $%04X: %s" % (cpu.pc, e)

print("stop:", stop_reason)
print("steps", n, "A=%02X X=%02X Y=%02X SP=%02X PC=%04X" % (cpu.a, cpu.x, cpu.y, cpu.sp, cpu.pc))
print("last pcs:", " ".join("%04X" % p for p in history[-30:]))
print("zero page: " + " ".join("%02X:%02X" % (i, mem[i]) for i in range(0x10, 0x40)))
print("screen attr bytes 0..4 of lines 0,24,100,172:",
      ["%02X" % mem[SCREEN + y * 40 + i] for y in (0, 24, 100, 172) for i in range(5)])

if '--screen' in sys.argv:
    for y in range(0, 200, 2):
        base = SCREEN + y * 40
        line = []
        for b in range(40):
            v = mem[base + b]
            if (v & 0x60) == 0:
                line.append(':' if (v & 0x18) else '.')
            else:
                line.append(''.join('#' if v & (1 << (5 - i)) else ' ' for i in range(6)))
        print("%3d %s" % (y, ''.join(line)))

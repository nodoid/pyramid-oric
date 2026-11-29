#!/usr/bin/env python3
"""Wrap a binary in an Oric .tap file (OSDK/Oricutron layout).

Block: 16 16 16 | 24 | 9 byte header | name NUL | data
header: 00 00 kind autorun endHi endLo startHi startLo 00
"""
import sys


def main():
    binary, tap, start = sys.argv[1], sys.argv[2], int(sys.argv[3], 0)
    name = sys.argv[4] if len(sys.argv) > 4 else "PYRAMID"
    data = open(binary, "rb").read()
    end = start + len(data) - 1
    if end > 0xFFFF:
        raise SystemExit("binary too long")
    hdr = bytes([0, 0, 0x80, 0xC7, (end >> 8) & 0xFF, end & 0xFF,
                 (start >> 8) & 0xFF, start & 0xFF, 0])
    out = bytes([0x16, 0x16, 0x16, 0x24]) + hdr + name.encode() + b"\0" + data
    open(tap, "wb").write(out)
    print("%s: %d bytes, load $%04X-$%04X" % (tap, len(out), start, end))


if __name__ == "__main__":
    main()

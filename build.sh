#!/bin/bash
# Build THE PYRAMID for the Oric-1/Atmos.
# Needs cc65 (ca65/ld65) and python3.
set -e
cd "$(dirname "$0")"
mkdir -p build

python3 tools/geninc.py src/graphics.inc
ca65 --cpu 6502 -g -o build/pyramid.o src/pyramid.s
ld65 -C src/pyramid.cfg -Ln build/pyramid.lbl -o build/PYRAMID.BIN build/pyramid.o
python3 tools/mktap.py build/PYRAMID.BIN build/PYRAMID.TAP 0x2540 PYRAMID

# demo build: skips the title screen, used for automated emulator screenshots
ca65 --cpu 6502 -g -D DEMO -o build/pyramid_demo.o src/pyramid.s
ld65 -C src/pyramid.cfg -Ln build/pyramid_demo.lbl -o build/PYRAMID_DEMO.BIN build/pyramid_demo.o
python3 tools/mktap.py build/PYRAMID_DEMO.BIN build/PYRAMID_DEMO.TAP 0x2540 PYRAMID

ls -l build/PYRAMID.BIN build/PYRAMID.TAP build/PYRAMID_DEMO.TAP

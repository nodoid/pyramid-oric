# The Pyramid — Oric-1 / Atmos port

A 6502 assembly port of *The Pyramid* (Fantasy Software, 1983, ZX Spectrum) for the
Oric-1 / Atmos, rendering in HIRES (240×200) and loading from a `.tap` file or a
bootable disk image.

![Title screen](docs/title.png)
![Chamber](docs/chamber_oricutron.png)

| chamber 1 | chamber 2 | carrying the crystal | neutralised field |
| --- | --- | --- | --- |
| ![](docs/chamber_sim.png) | ![](docs/chamber2_sim.png) | ![](docs/carry_sim.png) | ![](docs/gate_open_sim.png) |

The original running — a clip replayed from the RZX Archive playthrough with
SkoolKit's Z80 simulator (map screen, then chamber 3 in play):

![The ZX Spectrum original](docs/spectrum.gif)

Each chamber's aliens, colours and starting formation come from the original.
Between chambers the pyramid is drawn again with the route so far in red:

![Map screen](docs/map.png)

`docs/comparison.png` puts four Spectrum chambers beside the same four on the Oric:

![Side by side](docs/comparison.png)

## Documentation

| page | contents |
| --- | --- |
| [docs/manual.md](docs/manual.md) | the player's manual — controls, crystals, force fields, routes, hints |
| [docs/architecture.md](docs/architecture.md) | internals — memory map, HIRES layout, frame loop, zero page, chamber tables, tape format |
| [docs/original.md](docs/original.md) | where each piece of chamber data came from and how the port was checked against the original |
| [docs/screens.md](docs/screens.md) | gallery — every screenshot and clip, captioned |
| [docs/testing.md](docs/testing.md) | the py65 harness, the checks, autoplay and the emulator captures |

## Build

Requires [cc65](https://cc65.github.io) (`ca65`, `ld65`) and Python 3.

```sh
./build.sh
```

Outputs:

| file | purpose |
| --- | --- |
| `build/PYRAMID.TAP` | the game, autoruns on `CLOAD""` (15576 bytes, `$2540-$6202`) |
| `build/PYRAMID_DEMO.TAP` | same build with the title skipped (used for automated emulator captures) |
| `dist/PYRAMID.TAP` | a built copy of the game, committed so it can be run without cc65 |
| `dist/PYRAMID.dsk` | the same game on a bootable Sedoric disk (Microdisc), autorun |
| `build/PYRAMID.BIN` | raw binary, load address `$2540` |
| `build/pyramid.lbl` | label file used by the test harness |

## Run

Oricutron (tape auto-inserts and turbo-loads):

```sh
oricutron -R soft --turbotape on -t build/PYRAMID.TAP
```

The game loads at `$2540` (`PYRAMID`), enables HIRES and draws the title screen.
Press **SPACE** to start.

From the disk image, with a Microdisc controller fitted:

```sh
oricutron -m atmos -R soft -k microdisc -d dist/PYRAMID.dsk
```

Boot it and Sedoric 3 comes up, then runs the game (the disk's INIST is
`CLS:PYRAMID`). The tape and the disk carry the same binary.

## Controls

| key | action |
| --- | --- |
| ← / → | move left / right |
| ↑ / ↓ | move up / down |
| SPACE | fire — the shot leaves the side the capsule is facing (two shots on screen) |

The capsule starts facing left, as on the original's chamber screens, and turns as
it moves left or right; the artwork mirrors with it.

## How the game works

* The pyramid has 15 levels holding 1, 2, … 15 chambers — 120 chambers in all,
  numbered left to right and top to bottom exactly as in the original (level 1 is
  chamber 1; level 15 is chambers 106–120). The scoreline shows the chamber number,
  the level, shield (`P`), the aliens still to atomize before the next crystal
  (`A`), the chamber points counting down from 9999 (`S`) and the lives left.
* The left exit keeps the position on the next level (`chamber += level`); the
  right exit also drops a level but shifts one chamber right (`+= level + 1`), so
  different exits give different routes.
* **Aliens**: each chamber starts with the original's own alien count (5–8), its
  own designs, colours and starting formation, all taken from the Spectrum chamber
  screens. Shooting one removes it (it reappears later through the top of the
  chamber). Touching one atomizes it but burns shield energy — 2 units plus the
  level number. Shield is restored to 100 on entering a chamber; when it reaches
  zero the capsule is destroyed and a life is lost. The aliens do not shoot: in the
  original they are contact hazards, as the manual describes.
* **Crystal**: released when the `A` counter reaches zero. It falls from the top and
  cycles through three energy states:
  * **white** — destroys aliens that touch it, cannot be picked up, contact burns shield;
  * **yellow** — cannot be picked up and is destroyed if an alien touches it;
  * **cyan** — can be picked up. The capsule turns cyan while carrying it, and the
    crystal is lost if an alien hits the capsule.
* **Force fields**: each exit is guarded by a field with four energy states —
  yellow (strongest), cyan, green, magenta. Flying over an exit while carrying drops
  the crystal and weakens the field by one state; dropping onto a magenta field
  neutralises it and the exit becomes a clear gap. Each of the two exits has its own
  field, and both start at the strength the original gives that chamber (magenta one
  crystal, green two, cyan three, yellow four), from a 120-entry table taken off the
  original's chamber screens.
* **Firing** is one-directional: the shot leaves the nozzle on the side the capsule
  faces, and the sprite is drawn mirrored so the nozzle always matches. Two shots
  can be in flight, each keeping the direction it was fired in even if the capsule
  turns afterwards.
* **Map screen**: leaving a chamber shows the whole 15-level pyramid, every chamber
  visited so far in red, the one you are about to enter in white, the chamber and
  level numbers and the score. Press **P** (any row-4 key works too) to go on. The
  route bitmap is 15 bytes of zero page, one bit per chamber, cleared by a new game.
* **Scoring**: each chamber starts at 9999 points and the score ticks down with time;
  whatever is left is added to your score when you leave. Reaching level 15's exits
  escapes the pyramid (shown with the final score).

## Oric implementation notes

* The HIRES screen lives at `$A000`, 40 bytes per scanline. Every line starts with a
  mode byte `$1C` so the display stays in HIRES regardless of what the ROM left the
  ULA doing, followed by an ink attribute, a paper attribute, then pixel bytes.
* Sprites carry their own colour: each sprite row is written as
  *ink attribute* + *pattern bytes* (`draw2` for 12-pixel sprites, `draw3` for the
  18-pixel capsule, `put_attr`), so aliens, the crystal, the walls and the force
  fields can be different colours on the same scanline. In HIRES an attribute
  applies to the rest of the scanline, so every sprite re-asserts its colour
  immediately before its own pixels.
* The capsule is the original's bubble with Ziggy inside it: 18×16 pixels, three
  bytes per row, drawn three rows above `prow` so it stays centred on the same
  12×10 box that movement, exits and collisions use.
* Walls and force fields are redrawn every frame after the sprite erase pass, so
  moving sprites do not punch holes in them.
* Text uses a 5×7 font generated into `src/graphics.inc` by `tools/geninc.py`
  (every pattern byte has bit 6 set so it is never mistaken for an attribute).
* Keyboard input uses the ROM routine at `$F561` (`A` = start row, `X` = column mask),
  scanning row 4 for left/right/up/down/space. The game also sets the VIA itself
  (`DDRA = $FF` for the AY data bus, `DDRB = $F7` so PB3 stays the key input) — the
  ROM's own values, needed because the game can take over before its boot has run.
* Sound goes through the ROM's `WriteToAY` (`$F590`): the byte travels on VIA port A
  (`$030F`) while PCR (`$030C`) drives the AY's BDIR/BC1. Short tone-A blips for
  firing, kills, crystal pickup, a field drop, a shield hit and leaving a chamber.
  One note at a time, volume zeroed after a few frames.
* Every chamber is open, like the original's: the aliens themselves are the
  obstacle. Walls are not drawn and do not block the capsule.

## Verification

* **`tools/checks.py`** — 37 deterministic assertions. Each forces one situation by
  writing the game's own variables and then runs real frames, so the code paths are
  the game's: crystal states (white atomises aliens, yellow is destroyed, white/yellow
  cannot be picked up, cyan is), all four field states per drop, exit with an open
  field, score banking, chamber/lives reset, wall layout change, the right-hand route,
  losing a life and game over, the full 15-level descent and the escape screen, and
  the AY register write on firing, the firing direction (left at the start, right
  after moving right), and the map screen (route bitmap, the wait for P, and P
  starting the next chamber). Run: `python3 tools/checks.py`.
* **`tools/autoplay.py`** — a headless autoplayer that runs the real `.tap` under py65,
  reads the zero page each frame and steers the capsule (shoot, collect, deliver,
  exit). It turns to face before firing; it clears chambers 1, 2, 4 and 7 unpoked
  in ~3000 frames with all three lives (score 20097). The frame delay is patched out so a
  chamber takes seconds; game logic is untouched. Run: `python3 tools/autoplay.py 2500`.
* **`tools/genchambers.py`** — regenerates `src/chambers.inc` from the original's
  120 chamber screens: the `A` target, alien count, starting positions, colours and
  12×12 artwork.
* **`tools/compare.py`** — writes `docs/comparison.png`, four Spectrum chambers
  beside the same four rendered by the port.
* **`tools/spectrum_clip.py`** — replays the original's RZX recording with SkoolKit
  and writes `docs/spectrum.gif` (plus `docs/spectrum_frames.png`, a contact sheet).
  `python3 tools/spectrum_clip.py [start] [end] [step]` shows any other window;
  frames 3200–3700 are chamber 3 being played.
* **`tools/shots.py`** — regenerates the simulator screenshots in `docs/`.
* **Oricutron 1.2** (built from source) loads `build/PYRAMID.TAP`, autoruns it and
  plays: SPACE starts the game and the chamber runs with the original's aliens.
  `docs/title.png` and `docs/chamber_oricutron.png` are emulator captures of the
  current build. `PYRAMID_DEMO.TAP` (title skipped) is still used by the harness.

## Checked against the original

The port was checked against the ZX Spectrum release using its inlay/manual text, a
20-minute RZX playthrough from the RZX Archive (replayed headlessly with
SkoolKit's Z80 simulator), and the 120-chamber screenshot map at
`maps.speccy.cz`. The important findings:

* **The map is the same.** The 15-level pyramid holds 1…15 chambers numbered
  1–120 top-down, and the recording's visited chambers are 1 → 2 → 4 → 7 → 11 →
  16 → 22 → 29 → 37 → 46 → 56 → 67 → 79 → 92 → 106 — exactly
  `chamber += level` for the left exit, which is the port's rule. The right exit
  is `chamber += level + 1`, including from the rightmost chamber of a level
  (chamber 3 → 6; covered by `checks.py`).
* **The rules match the manual**: three crystal states, the cyan pickup and capsule
  colour, four force-field states, shield 100 per chamber, the 9999-point
  countdown, two exits, 120 chambers on 15 levels.
* **Force fields match the original's data**: all 120 chambers' two starting field
  states were read from the original's own screens (e.g. chamber 1 is magenta/magenta,
  chamber 2 green/green, level 9 yellow/yellow) and are now used by the port.
* **Chamber contents match too**: the `A` target (12, 16, 20, 24, 28, 30, 32, 36,
  42), the alien count (5–8), their starting positions, colours and artwork were
  extracted from the same 120 screens by `tools/genchambers.py` and drive the
  build, with no invented wall layouts. `tools/compare.py` shows the result side
  by side with the original.

## Known deviations from the Spectrum original

* **Map screen**: the port draws the pyramid, the red route and the chamber/level
  numbers, but not the original's `KEY NO.` box (the key-number puzzle and the coded
  high scores are not implemented), and the layout is the port's own rather than a
  copy of the Spectrum screen.
* **Alien artwork** is a 12×12 reduction of the original's 16×16 sprites, so the
  designs are recognisable but less detailed; animation frames are the port's own.
  The capsule is an 18×16 redrawing of the original's 22×21 bubble.
* **Ending**: the original's goal is the inner sanctum, chamber 113 (the centre of
  level 15); the port ends the game when you leave level 15.
* **Lives**: the port gives three; the original's life count is not documented.
* **Sound** is a handful of AY blips, not the original's effects.

## Layout

```
src/pyramid.s        game source (ca65)
src/pyramid.cfg      linker config (CODE at $2540, RODATA, BSS)
src/graphics.inc     generated font + sprites
src/chambers.inc     generated per-chamber A, aliens and artwork
tools/geninc.py      generates graphics.inc
tools/genchambers.py generates chambers.inc from the original screens
tools/compare.py     Spectrum vs Oric comparison sheet
tools/spectrum_clip.py  replays the original RZX into docs/spectrum.gif
tools/mktap.py       writes the Oric .tap (autorun header)
tools/simrender.py   py65 harness: runs the tap, injects keys, renders PNG
tools/autoplay.py    headless player used for the chamber loop test
tools/checks.py      deterministic gameplay checks
tools/shots.py       regenerates docs/ screenshots
build.sh             build script
dist/                committed copy of the built tape
docs/                screenshots and the documentation pages
work/                original tape, Fuse/Oricutron scratch, capture scripts (git-ignored)
```

## Licence

The DILLIGAF licence ("Do I Look Like I Give A F***"): do what you like with it -
copy, change, sell, port it - with no attribution and no warranty. The full text is
in [LICENSE](LICENSE). It is not an OSI-approved licence, which will surprise nobody.

# The original, and how the port was checked against it

*The Pyramid* is a 1983 ZX Spectrum game from Fantasy Software. This is an unofficial
tribute port: the data that makes each chamber what it is comes from the original
rather than from imagination, and this page records where each piece came from so it
can be re-derived.

## Source material

Everything the tools read is in `work/original/` (git-ignored, 102 MB of scratch in
total):

| file | what it is |
| --- | --- |
| `Pyramid_The_1983_Fantasy_Software.z80` | snapshot of the original |
| `pyramid.rzx` | a 20-minute playthrough from the RZX Archive |
| `pyramid_screens.png` | all 120 chamber screens, from the `maps.speccy.cz` map |

Plus the inlay/manual text, used for the rules (crystal states, force fields, the
9999-point countdown, the two exits, 120 chambers on 15 levels).

## Extracting the chamber data

`tools/genchambers.py` reads `pyramid_screens.png` and, for each of the 120 chambers,
pulls out:

* the **`A` target** (aliens to atomize) from the chamber's scoreline,
* the **alien count**, their **starting positions** and **ink colours**,
* the **alien artwork** — one 16×16 single-colour sprite per alien, downsampled to
  the Oric's 12×12 two-byte format.

The result is `src/chambers.inc`. Distinct artwork is de-duplicated, which is why 120
chambers share 174 sprites between them.

The **two force-field strengths** per chamber come from the same screens: the field
bars at the exits are visible in their four colours, and the port's `fld_tab` packs
both of them into one byte per chamber (high nibble left, low nibble right).

The **capsule** is an 18×16 redrawing of the original's 22×21 bubble around Ziggy —
`tools/geninc.py` draws it twice, once mirrored, so the nozzle matches the direction
the capsule faces. Alien animation frames and the font are the port's own.

## The route

Replaying the RZX recording and noting which chamber each screen shows gives the
route the player took:

```
1 → 2 → 4 → 7 → 11 → 16 → 22 → 29 → 37 → 46 → 56 → 67 → 79 → 92 → 106
```

Every step is exactly the level number: 1+1, 2+2, 4+3, 7+4 … 92+14. That is the
port's left-exit rule, so the map numbering (chambers 1–120, left to right, top to
bottom, level *n* holding *n* chambers) is the original's. The right exit adds
`level + 1`, which reaches the chamber one place further along the next level —
including from the rightmost chamber of a level, chamber 3 → 6, which `checks.py`
covers.

## What matches

* **The board**: 15 levels, 1…15 chambers, 120 chambers, same numbering.
* **The rules**: three crystal states, cyan pickup with the capsule turning cyan, four
  force-field states, shield 100 per chamber, 9999-point countdown, two exits.
* **Per-chamber data**: `A` target (12, 16, 20, 24, 28, 30, 32, 36, 42), alien count
  (5–8), starting formation, colours, artwork and both field strengths, for all 120
  chambers.
* **The look**: `tools/compare.py` puts four Spectrum chambers beside the same four
  rendered by the port (`docs/comparison.png`), and `tools/spectrum_clip.py` replays
  the recording into `docs/spectrum.gif`.

## What differs, and why

| area | original | port |
| --- | --- | --- |
| map screen | pyramid plus a `KEY NO.` box and coded high scores | pyramid, red route, current chamber in white, chamber/level/score; no key-number puzzle |
| alien art | 16×16, animated | 12×12 reduction, port's own animation frames |
| capsule | 22×21 bubble | 18×16 redrawing |
| ending | inner sanctum, chamber 113 | game ends on leaving level 15 |
| lives | not documented | three |
| sound | full effects | a handful of AY blips |

The map screen's `KEY NO.` box belongs to the original's high-score protection: codes
were printed for scores, and the key number changed per game. Without that system the
box would be decoration, so the port draws the pyramid larger instead. The inner
sanctum would need a 16th chamber type outside the 120-chamber table, and the
deviations are listed rather than hidden. Alien artwork is smaller because the Oric's
HIRES pixels are not square and the playfield is 168 pixels wide, not 256.

## Re-running the comparison

```sh
python3 tools/genchambers.py      # rebuild src/chambers.inc from the screens atlas
python3 tools/compare.py          # docs/comparison.png
python3 tools/spectrum_clip.py    # docs/spectrum.gif + docs/spectrum_frames.png
```

These need `work/original/` present. `genchambers.py` needs Pillow; `spectrum_clip.py`
needs SkoolKit.

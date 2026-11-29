# Internals

One ca65 source file (`src/pyramid.s`) plus two generated includes. No C, no library,
no interrupts: the game owns the machine and busy-waits for the vertical blank.

```
tools/geninc.py      -> src/graphics.inc   (font, sprites)
tools/genchambers.py -> src/chambers.inc   (per-chamber data, 174 alien sprites)
             src/pyramid.s + those two
             |
      ca65 -> ld65 (src/pyramid.cfg) -> build/PYRAMID.BIN
             |
      tools/mktap.py -> build/PYRAMID.TAP  (15576 bytes, $2540-$6202)
```

`build.sh` runs geninc, assembles, links twice (normal and `-D DEMO`, which skips the
title screen) and wraps both binaries in `.tap` files.

## Memory map

| address | use |
| --- | --- |
| `$0000-$00AF` | zero page: game state (below) |
| `$0100-$01FF` | stack — reset at the top of every chamber |
| `$0300-$0303` | VIA: ORB (keyboard), DDRB, DDRA |
| `$0314` | Microdisc control — written once at start to map the Oric ROM back |
| `$030C` / `$030F` | VIA PCR (AY BDIR/BC1) and ORA (AY data) |
| `$2540-$6202` | the whole program: code, strings, tables, sprite data |
| `$A000-$BF3F` | HIRES screen, 8000 bytes, 40 per scanline |
| `$BFDF` | ULA mode register |

`src/pyramid.cfg` puts `CODE`, `RODATA` and `BSS` all at `$2540`; `BSS` is empty, so
the binary is exactly what gets loaded. The linker's label file
(`build/pyramid.lbl`) is what the test harness uses to find routines and variables.

The screen is started by writing `$1C` (HIRES, 50 Hz) to `$BFDF` and is re-asserted at
the top of every frame, so the ROM cannot leave the ULA in another mode behind the
game's back.

## HIRES screen layout

Each scanline is 40 bytes:

```
$1C  ink  paper  p p p ... p          (37 pixel bytes = 148 pixels, 6 bits each)
 |    |     |
 |    |     +-- $10 | colour  : paper for the rest of the line
 |    +-------- $00 | colour  : ink for the rest of the line
 +--------------- mode byte
```

An attribute byte is any byte whose top two bits are clear (`v & $60 == 0`); pixel
bytes always have bit 6 set, so the font and every sprite row can never be mistaken
for one. Because an attribute lasts until the next one, `draw2`/`draw3`/`draw1` write
an ink attribute immediately before each sprite row that has pixels on it, via
`put_attr`. That is how aliens, the crystal, the force fields and the HUD can all be
different colours on the same scanline.

The playfield is `PLAY_XOFF 6` bytes in, `PLAY_COLS 28` bytes (168 pixels) wide, from
scanline 24 to 167 — 144 lines. Sprite columns are byte columns; `PLAYER_H 16` and
`PLAYER_PW 3` make the capsule 18×16, and `MAX_PROW_P = 128` keeps it inside the
playfield even though the movement box is only 12×10.

## The frame

```
frame_loop
    inc frame
    read_input        arrows + space through the ROM scanner
    erase_all         erase the capsule, aliens, crystal, both shots
    draw_walls        chamber pillars — nothing while lay = 0 (see below)
    draw_gate_l/r     the two force fields, at their current strength
    update_player     move, turn, fire, test the exits
    update_aliens     bounce around the playfield, respawn through the top
    update_shots      move both shots, hit aliens
    update_crystal    fall, cycle white/yellow/cyan, land
    collisions        capsule vs aliens, capsule vs crystal, crystal vs aliens
    draw_all          capsule (mirrored by pfacing), aliens, crystal, shots
    hud_tick          count the chamber score down
    sfx_tick          end the current AY note
    wait_frame        keep the ULA in HIRES, then busy-wait
```

Erasing first and redrawing last means each sprite is drawn once per frame; walls and
gates are redrawn in between so moving sprites cannot leave holes in them. The
original's chambers are open, so `lay` is always 0 and `draw_walls` returns
immediately — the routine and its pillar tables are kept because the erase pass runs
over the whole playfield and because the layout code is the natural place to put a
walled chamber if one is ever wanted.

`wait_frame` is a nested busy loop (10 × 256 iterations) written so the frame lands
near 50 Hz; `delay` (X = count) is the same loop for one-off pauses such as the pause
after a chamber is set up. The test harness replaces both with `RTS`.

## State machine

```
start -> title_screen --SPACE--> new_game -> chamber_init -> frame_loop
                                              ^                 |
                                              |                 | exit reached
                                        next_chamber <----------+
                                              |
                                     map_screen (waits for P)
                                              |
                                        chamber_init

frame_loop -> lose_life -> go_gameover -> title/SPACE
frame_loop -> escaped (left level 15) -> SPACE to play again
```

`chamber_init` resets the stack (`ldx #$FF / txs`) because an exit is reached from
inside the frame, not from the top of it. It then loads the chamber's `A` target,
field strengths, alien table entries and starting formation, resets shield to 100 and
the score to 9999, marks the chamber visited, shows the map (except on the very first
chamber), and falls into `frame_loop`.

`new_game` clears the 15-byte `visited` bitmap. `map_screen` has a harness hook:
`mskip` non-zero skips the wait for **P**, which is how the automated tests get
through fifteen chambers.

## Zero page

| address | name | meaning |
| --- | --- | --- |
| `$10`–`$16` | `pcol` `prow` `power` `kills` `carry` `plive` `lives` | capsule column/row, shield, aliens left, carrying, alive, lives |
| `$17` | `exside` | which exit was reached (0 left, 1 right) |
| `$18` `$19` | `chlo` `chhi` | chamber number |
| `$1A` `$1B` | `sclo` `schi` | score |
| `$1C` `$1D` | `avlo` `avhi` | chamber points, 9999 counting down |
| `$1E` | `frame` | frame counter |
| `$1F` `$20` | `fldL` `fldR` | left/right field state (0 = neutralised … 3 = yellow) |
| `$21` | `keys` | this frame's key bits |
| `$22`–`$27` | `cact` `cst` `ccol` `crow` `ctime` `dirty` | crystal active, state, position, timer |
| `$28` | `firecd` | fire cooldown |
| `$2C` `$2D` | `scorelo` `scorehi` | total score |
| `$30`–`$35` | `digits` | number-printing buffer |
| `$36`–`$39` | `txtlo` `txthi` `lvl` `strix` | text pointer, level, sprite index |
| `$3D`–`$3F` | `apt` `spdm` | attribute pointer, alien speed mask |
| `$40`–`$6F` | `ax` `ay` `adx` `ady` `aal` `atim` | eight aliens: position, velocity, alive, timer |
| `$74`–`$79` | `sx` `sy` `sact` `sdir` | two shots: position, active, direction |
| `$7B`–`$7F` | `lay` `clev` `cpos` `sfxdur` `atgt` | layout, level, position on level, AY note length, A target |
| `$80`–`$87` | `acolp` | alien ink colours for this chamber |
| `$88`–`$8F` | `asprp` | alien artwork indices |
| `$90`–`$9E` | `visited` | 15 bytes, one bit per chamber |
| `$A0`–`$A9` | `mt_*` `mfirst` `mskip` `pfacing` | map screen scratch, first-chamber flag, harness hook, capsule facing |

The harness (`tools/autoplay.py`) mirrors this list as Python constants, so treat the
two as one table: change an address in `pyramid.s` and the tool needs the same edit.

## Chamber data

`src/chambers.inc`, generated from the original's 120 chamber screens, is indexed by
chamber number minus one (0–119):

| table | contents |
| --- | --- |
| `ch_a` | `A` target: aliens to atomize (12–42) |
| `ch_n` | alien count (5–8) |
| `ch_x` `ch_y` | eight starting positions, playfield columns/rows |
| `ch_c` | eight ink colours |
| `ch_s` | eight artwork indices into `alien0`…`alien173` |
| `alien_lo` `alien_hi` | low/high bytes of each sprite's address |
| `alien0`–`alien173` | 12×12 artwork, two bytes per row |

Alien artwork is shared between chambers: 174 distinct sprites cover all 120
chambers. `chamber_init` copies that chamber's eight entries into `acolp`/`asprp`, and
`spawn_aliens` uses them for the starting formation; aliens respawning through the top
reuse the same entries.

In `src/pyramid.s` itself:

| table | contents |
| --- | --- |
| `base_num` | first chamber number of each level: 0, 0, 1, 3, 6, 10 … 105 |
| `fld_tab` | two field states per chamber, packed as one byte (high nibble left, low nibble right) |
| `bit_tab` | bit masks for the `visited` bitmap |
| `wall_ink`, pillar tables | layout data for `draw_walls` |

`chamber_init` reads the chamber number from `base_num[level] + position + 1`, takes
the two field nibbles from `fld_tab[chamber-1]`, and looks up `ch_a` so the `A` target
matches the original.

## Input

Keys come from the ROM's matrix scanner at `$F561` (A = start row, X = column mask,
returns the row with bit 7 set or 0). `read_input` scans row 4 four times with the
masks `$DF` (left), `$7F` (right), `$F7` (up), `$BF` (down) and `$FE` (space), because
the ROM returns the whole row rather than one key. The map screen scans row 5 for
**P** (mask `$F7`).

The game sets the VIA up itself (`DDRA = $FF` so port A drives the AY data bus,
`DDRB = $F7` so PB3 stays an input) rather than trusting the ROM's boot, since a tape
autorun can take over early.

The very first thing `start` does after switching to HIRES is write `$82` to `$0314`:
when the game is loaded from the disk image, Sedoric and the Microdisc ROM have their
own code over the top of the address space, and `$F561`/`$F590` would no longer be
the BASIC ROM's keyboard and AY routines. Bits 1 and 7 of `$0314` bring the Oric ROM
back and drop the disk ROM, so the two ROM calls work the same from tape and from
disk. On a machine with no disk controller the address is not decoded and the write
does nothing.

## Sound

`WriteToAY` (`$F590`) is called with A = AY register, X = value; it does the VIA
handshake the AY needs. Effects are a single tone-A note whose length lives in
`sfxdur` and is counted down by `sfx_tick`: firing, an alien atomized, the crystal
picked up, a field weakened, a shield hit and leaving a chamber. One note at a time,
volume zeroed at the end.

## The tape file

`tools/mktap.py` writes the Oric layout:

```
16 16 16 | 24 | 9-byte header | name NUL | data
```

The header is `00 00 $80 $C7 endHi endLo startHi startLo 00` — kind `$80` with the
high bit set marks an autorun block, hence `$C7`. For this build that is start
`$2540`, end `$6202`, name `PYRAMID`.

## The disk image

`dist/PYRAMID.dsk` is the same binary on a 3-inch disk, for machines with a
Microdisc controller. It is an `MFM_DISK` container: a 256-byte header (one side, 21
tracks, geometry 1) followed by one 6400-byte raw MFM track per track — 60 bytes of
`$4E` gap, then per sector `12×$00`, `A1 A1 A1 FE`, the 4-byte ID (track, side,
sector, size), a CCITT CRC, `22×$22`, `12×$00`, `A1 A1 A1 FB`, 256 data bytes and a
CRC.

Inside is a standard Sedoric 3 disk:

| | |
| --- | --- |
| label | `THE PYRAMID` |
| file | `PYRAMID.COM`, `$2540-$6202`, exec `$2540`, 61 sectors |
| INIST | `CLS:PYRAMID` — runs the game as soon as Sedoric boots |
| system sectors | track 20: boot/init sector 1, VTOC sector 2, directory sector 4 |

The track-0 boot code and the filesystem come from **Sedoric 3**, so the disk is
bootable on its own. The image was produced with the OSDK/Euphoric `tap2dsk` V2.1
(from `build/PYRAMID.TAP`, which stores the tape's own name, start and end), then
converted from the old `ORICDISK` container to `MFM_DISK` — the 120-line Python
converter that does this lives in the scratch tree, not in the repository, because
the Sedoric DOS bytes it needs are not ours to vendor. `tools/checks.py` and the
other harness tools use the tape builds; the disk is a distribution format only.

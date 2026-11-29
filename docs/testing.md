# Testing and tooling

There is no emulator in the test path. Every tool loads the actual `.tap` into a 6502
emulator (py65) and runs the game's own code; the only things stubbed are the two ROM
routines, the keyboard and the frame delay. Screens are rendered straight out of
`$A000` to PNG, so a test can assert on what the player would see.

```
build/PYRAMID.TAP (or PYRAMID_DEMO.TAP)
        |
        +-- py65 MPU, 64K RAM, binary copied to $2540
        |     $F561 -> stub: returns $84 when the mask at $02FF matches
        |     $F590 -> stub: records (register, value) writes to $030F
        |     wait_frame/delay -> patched to RTS (timing only)
        |
        +-- frame stepping: run until PC == frame_loop, hold a key, repeat
        +-- zero page read/write for state and for forcing situations
        +-- simrender.render(): $A000 -> PNG using the eight Oric colours
```

## Requirements

* Python 3 with **py65** installed, and **Pillow** for the tools that write PNG/GIF.
* The harness inserts
  `/Users/pauljohnson/Library/Python/3.9/lib/python/site-packages` into `sys.path`
  directly (a leftover from this machine). If py65 lives elsewhere, either drop that
  line or set `PYTHONPATH`.
* `build/` must contain the `.lbl` files — they are how the harness finds `frame_loop`,
  `wait_frame` and `delay`. Run `./build.sh` first; a stale `.lbl` will send the
  harness to the wrong addresses.

## Frame stepping

`autoplay.Game` loads `build/PYRAMID_DEMO.TAP` (title skipped) and drives it:

```python
g = A.Game()
g.to_frame()                 # run until the first frame_loop entry
g.frame(A.choose(g.mem))     # run exactly one frame with that key held
g.keys(0, 60)                # sixty frames with nothing pressed
g.state()                    # zero page as a dict
g.shot('docs/foo.png')       # current screen as a PNG
```

A held key is written to `$02FF`; the keyboard stub returns `$84` only when the mask
the game is scanning matches it, which is how a key press reaches `read_input`. On
entering `frame_loop`, `to_frame` sets `mskip` (`$A7`) so the map screen does not stop
and wait for **P**.

## The tools

| tool | what it does |
| --- | --- |
| `tools/simrender.py` | the emulator harness and PNG renderer; also runs the binary standalone with optional key windows and a PC trace |
| `tools/autoplay.py` | controller (`choose()`), `Game` frame stepping, state reading; run standalone for a full play (`python3 tools/autoplay.py 2500`) |
| `tools/checks.py` | 37 deterministic assertions, each forcing one situation and then running real frames |
| `tools/shots.py` | regenerates `docs/title_sim.png`, `chamber_sim.png`, `chamber2_sim.png`, `carry_sim.png`, `gate_open_sim.png`, `escaped_sim.png` |
| `tools/compare.py` | `docs/comparison.png`: four Spectrum chambers beside the same four from the port |
| `tools/spectrum_clip.py` | replays `work/original/pyramid.rzx` with SkoolKit into `docs/spectrum.gif` and `docs/spectrum_frames.png` |
| `tools/pngview.py` | opens a rendered PNG in a window for a quick look |
| `tools/simdebug.py` | small tracing helper for chasing a specific frame |

`python3 tools/checks.py` prints one line per check and ends with `0 checks failed`
(exit status 1 if anything fails).

## What `checks.py` covers

Each check writes the game's variables to the values play would produce and then runs
real frames, so the code path under test is the game's own:

* crystal states — white atomizes aliens, yellow is destroyed by them, white and
  yellow cannot be picked up, cyan can;
* all four force-field states on a field drop, and an exit with a neutralised field;
* score banking on exit, chamber and lives reset, the wall/layout variable, the
  right-hand exit rule (`chamber + level + 1`);
* losing a life, game over, the full 15-level descent and the escape screen;
* the AY register write on firing, the firing direction (left at the start, right
  after moving right);
* the map screen: the `visited` bitmap, the wait for **P**, and **P** starting the
  next chamber.

## Autoplay

`python3 tools/autoplay.py 4000` plays the real tape headlessly: it reads the zero
page every frame, turns to face before firing, collects the cyan crystal, drops it on
the weaker field and leaves through the open exit. Unpoked, it clears chambers 1, 2, 4
and 7 in about 3000 frames with all three lives and a score of 20097. The frame delay
is patched out, so a chamber takes seconds; game logic is untouched.

## Emulator

Oricutron 1.2 (built from source, in `work/Oricutron.app`) is used for the real-hardware
check and the captures in `docs/`:

```sh
cd work/Oricutron.app/Contents/MacOS
./oricutron -m atmos -R soft --turbotape on -t ../../../build/PYRAMID.TAP
```

`docs/title.png` and `docs/chamber_oricutron.png` are screenshots of the running
emulator (`screencapture -x -R640,266,640,462`), not of the simulator.

The disk image is checked the same way, with a Microdisc controller instead of a
tape:

```sh
./oricutron -m atmos -R soft -k microdisc -d ../../../dist/PYRAMID.dsk
```

Sedoric boots from the image and runs the game, which comes up on its title screen.
That is the check that matters for the disk: the harness runs the tape builds, so it
cannot catch a mistake in the disk image itself. When addressing the emulator window
for a screenshot, use the process's own window (System Events, by pid): synthetic
key presses only reach the machine while a key is physically held, so a booted disk
can be photographed at the title screen but not driven into a chamber from a script.

## Limitations

* Synthetic keystrokes into Oricutron are unreliable on this setup (keys only work
  while physically held), so interactive checks that need a key sequence are done in
  py65 instead. The emulator is used for load-and-look, which is what its captures
  show.
* The harness patches `wait_frame` and `delay` to `RTS`, so it says nothing about
  frame rate. Timing is a real-hardware/emulator question.
* `tools/spectrum_clip.py` and `tools/genchambers.py` need `work/original/`, which is
  not in the repository.

# Screens

Every image in `docs/`, with a note on what it shows and where it came from. Two
sources are mixed: **simulator** shots come from `tools/shots.py`, which renders the
game's own `$A000` screen from the py65 harness; **emulator** shots are screenshots of
Oricutron running the real tape.

## Title

![Title screen](title_sim.png)

*Simulator.* The title with the HUD colours already set up: `THE PYRAMID`, `BY FANTASY
SOFTWARE`, the three instruction lines and `PRESS SPACE TO START`.

![Title screen in Oricutron](title.png)

*Emulator.* The same title screen on the real tape in Oricutron, tape stripes at the
bottom of the frame.

## Chambers

| | |
| --- | --- |
| ![Chamber 1, simulator](chamber_sim.png) | ![Chamber 2, simulator](chamber2_sim.png) |
| **Chamber 1.** Three aliens of the original's colours, both exits' fields at magenta, `A12 P100` and the score counting down from 9999. | **Chamber 2.** Its own alien count, artwork and colours, taken from the original's second chamber screen. |

![Chamber 1 in Oricutron](chamber_oricutron.png)

*Emulator.* The real tape loaded and played in Oricutron: chamber 1 with the capsule
facing left, the magenta field dashes at both exits, and the tape-loading stripes still
at the bottom of the screen.

## In play

![Carrying the crystal](carry_sim.png)

*Simulator.* Ziggy's capsule carrying the cyan crystal — the capsule itself turns cyan
while carrying, as on the original. Both fields are still magenta, so one drop will
open an exit.

![An exit opened](gate_open_sim.png)

*Simulator.* The crystal has been dropped on the left field: the dashes at the left
exit are gone and the capsule is back to its normal colour. The right field is still
magenta.

![The map screen](map.png)

*Simulator.* Leaving a chamber: the whole pyramid, the current chamber in white, the
chambers visited so far in red, the chamber and level about to be entered, the score,
and the wait for **P**. The red bricks here are chambers 1, 2, 4 and 7 — the
left-exit route so far.

![The map screen at the start of a game](map_sim.png)

*Simulator.* The same screen early in a game: one red brick behind you, the chamber
about to be entered in white.

## The end

![Escaped the pyramid](escaped_sim.png)

*Simulator.* Leaving level 15: `YOU ESCAPED THE PYRAMID`, the final score, and the
prompt to play again.

## Against the original

![Four chambers side by side](comparison.png)

`tools/compare.py` — four Spectrum chambers (top) beside the same four rendered by the
port (bottom).

![The Spectrum original running](spectrum.gif)

`tools/spectrum_clip.py` — a five-second clip of the original, replayed frame by frame
from the RZX Archive recording with SkoolKit's Z80 simulator: map screen (chamber 4,
level 3), then chamber 3 being played.

![Spectrum frames](spectrum_frames.png)

The same replay as a contact sheet — frames 3200, 3282, 3364, 3446, 3528 and 3610, so
the individual screens can be read at full size.

## Regenerating

```sh
python3 tools/shots.py            # title_sim, chamber_sim, chamber2_sim, carry_sim,
                                  # gate_open_sim, escaped_sim
python3 tools/compare.py          # comparison.png
python3 tools/spectrum_clip.py    # spectrum.gif, spectrum_frames.png
```

`title.png` and `chamber_oricutron.png` are Oricutron captures; see
[testing.md](testing.md) for the emulator command.

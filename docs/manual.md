# The Pyramid — player's manual

Ziggy's capsule is inside a pyramid of 15 levels holding 120 chambers. Shoot the
chamber's aliens to release its crystal, carry the crystal to an exit, and use it to
burn through the force field guarding that exit. Go through the gap and you drop to
another chamber. Work down to the bottom and out.

![Chamber 1](chamber_sim.png)

## Loading

Load the tape and the game autoruns:

```sh
oricutron -R soft --turbotape on -t dist/PYRAMID.TAP
```

On a real Oric, `CLOAD""` (the tape has an autorun header). The title screen appears
after a few seconds; press **SPACE** to start. The HIRES screen then shows the
chamber with the status lines underneath.

## Controls

| key | action |
| --- | --- |
| ← / → | move left / right — also turns the capsule to face that way |
| ↑ / ↓ | move up / down |
| SPACE | fire — the shot leaves the side the capsule is facing |
| P | on the map screen, start the next chamber (any row-4 key works) |

Two shots can be in flight at once, each keeping the direction it was fired in even
if the capsule turns afterwards.

## The status lines

```
A 12  P 100  S 9219  L 01
CHAMBER 001   LIVES 3
```

| field | meaning |
| --- | --- |
| `A` | aliens still to atomize before this chamber's crystal appears |
| `P` | shield energy, 0–100; restored to 100 on entering a chamber |
| `S` | chamber score, counting down from 9999 while you take your time |
| `L` | pyramid level, 1 at the top |
| `CHAMBER` | chamber number, 1–120 |
| `LIVES` | capsules left |

## The chamber

Each chamber starts with the original's own alien count (five to eight), its own
alien designs, colours and starting formation, and its own `A` target (12, 16, 20,
24, 28, 30, 32, 36 or 42). Chambers are open: there are no walls, the aliens are the
obstacle.

**Aliens.** Shooting one atomizes it and counts towards `A`. When the last one is
atomized the crystal is released. Aliens come back in through the top of the chamber
after a while, so the chamber never empties for good — but the ones you have already
atomized stay counted. An alien that touches the capsule is atomized too, and burns
shield: 2 units plus the level number. The aliens do not shoot; in the original they
are contact hazards.

**The crystal.** When `A` reaches zero a crystal falls from the top of the chamber
and cycles through three energy states:

| state | what it does |
| --- | --- |
| white | destroys any alien that touches it; cannot be picked up; touching it burns shield |
| yellow | cannot be picked up; an alien that touches it destroys it |
| cyan | can be picked up — the capsule turns cyan while carrying it |

If an alien hits the capsule while you are carrying the crystal, the crystal is
lost. When the crystal is destroyed a fresh one appears after the usual delay, so a
chamber can always be finished.

**Force fields.** Both exits have their own field, with four energy states from the
strongest down:

| field | crystals needed to drop through it |
| --- | --- |
| yellow | four |
| cyan | three |
| green | two |
| magenta | one |

Fly over an exit while carrying the crystal: the crystal is dropped and the field
weakens by one state. Dropping onto a magenta field neutralises it and that exit
becomes a clear gap. Each chamber starts with the field strengths the original gives
it, taken off the original's 120 chamber screens — chamber 1 is magenta/magenta,
chamber 2 green/green, level 9 yellow/yellow.

**Exits.** Fly out of the left or right edge of the chamber through a dark gap. An
exit still covered by a field blocks the capsule.

## Score, shield and lives

The chamber's 9999 points tick down with time and whatever is left is added to your
score when you leave — so a chamber cleared quickly is worth more. Shield is 100 at
the start of every chamber; when it reaches zero the capsule is destroyed and a life
is lost. You start with three lives. Leaving through an exit always starts the next
chamber with full shield.

## The map screen

Leaving a chamber shows the whole pyramid: every chamber visited so far in red, the
one you are about to enter in white, the level and the score so far. Press **P** to
go on.

![The map screen](map.png)

## Routes

The pyramid's chambers are numbered left to right, top to bottom: level 1 is chamber
1 and level 15 is chambers 106–120. The two exits take different routes:

* **left exit** — `chamber = chamber + level`
* **right exit** — `chamber = chamber + level + 1` (one place further along the next
  level, including from the rightmost chamber of a level)

So the left exits alone run 1 → 2 → 4 → 7 → 11 → 16 → 22 → 29 → 37 → 46 → 56 → 67 →
79 → 92 → 106, which is the route the RZX Archive playthrough takes. The right exit
reaches the other chambers on each level.

The original's goal is the inner sanctum, chamber 113 in the middle of level 15. This
port ends the game when you leave level 15 — the escape screen with the final score.

## Hints

* **Turn before you fire.** The shot only leaves the side the capsule faces, so if an
  alien is behind you, tap the arrow that way and shoot.
* **Watch `A`.** Nothing else in the chamber changes it, so you can tell how close the
  crystal is without looking at the status line after every kill.
* **Deliver early.** The field drop is the whole job: carry the cyan crystal to the
  weaker field first, then use the next crystal on the other exit if you plan to come
  back.
* **Cross the middle carefully.** Aliens respawn through the top, so the centre of the
  chamber fills up while you are busy at one side.
* **A magenta field is a free exit.** One crystal and you are through; if a chamber
  starts with a magenta field, deal with that side first.

## Differences from the Spectrum original

See [the README](../README.md#known-deviations-from-the-spectrum-original). In short:
the map screen has no `KEY NO.` box, alien artwork is a 12×12 reduction of the
original's 16×16, the game ends at level 15 rather than at chamber 113, the port gives
three lives, and the sound is a handful of AY blips.
